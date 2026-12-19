import Foundation

/// Visual OCR profile for Indian identity documents: PAN Card, Aadhaar Card, and Indian Driving Licence.
///
/// Uses strict format validation (PAN 10-character pattern, Aadhaar 12-digit + Verhoeff checksum
/// or strong authority headers) and throws `.parsingFailed` when evidence is ambiguous.
public struct IndiaIDProfile: IDProfile, Sendable {
    public let name = "IndiaIDProfile"
    public let countryCode: String? = "IND"

    public init() {}

    public func parse(recognizedText: RecognizedText) throws -> IDCard {
        let lines = recognizedText.lines.map(\.text)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !lines.isEmpty else {
            throw SwiftScanError.noTextFound
        }

        let upper = recognizedText.text.uppercased()

        // Route 1: PAN Card (Income Tax Department)
        if let pan = extractPAN(from: lines, fullTextUpper: upper) {
            return buildPANCard(pan: pan, lines: lines, rawText: recognizedText.text)
        }

        // Route 2: Aadhaar Card (UIDAI)
        if let aadhaar = extractAadhaar(from: lines, hasAadhaarContext: isAadhaarContext(upper)) {
            return buildAadhaarCard(aadhaar: aadhaar, lines: lines, rawText: recognizedText.text)
        }

        // Route 3: Indian Driving Licence
        if let dl = extractIndianDL(from: lines) {
            return buildDrivingLicence(dlNumber: dl, lines: lines, rawText: recognizedText.text)
        }

        // Route 4: Indian Voter ID (EPIC)
        if let epic = extractVoterEPIC(from: lines, fullTextUpper: upper) {
            return buildVoterID(epic: epic, lines: lines, rawText: recognizedText.text)
        }

        throw SwiftScanError.parsingFailed(
            feature: "IDCardParser",
            reason: "Could not identify a valid PAN, Aadhaar, Driving Licence, or Voter ID number."
        )
    }

    // MARK: - PAN

    private func extractPAN(from lines: [String], fullTextUpper: String) -> String? {
        let hasPANContext = fullTextUpper.contains("INCOME TAX")
            || fullTextUpper.contains("PERMANENT ACCOUNT")
            || fullTextUpper.contains("PAN")
        // Standard PAN: 5 letters, 4 digits, 1 letter (4th char indicates entity type when no explicit header context)
        let pattern = hasPANContext
            ? #"\b([A-Z]{5}\d{4}[A-Z])\b"#
            : #"\b([A-Z]{3}[ABCFGHLJPT][A-Z]\d{4}[A-Z])\b"#
        for line in lines {
            if let match = ProfileParsingHelpers.firstCapture(in: line.uppercased(), pattern: pattern) {
                return match
            }
        }
        return nil
    }

    private func buildPANCard(pan: String, lines: [String], rawText: String) -> IDCard {
        let dobStr = extractDOB(from: lines)
        let dobDate = dobStr.flatMap { ProfileParsingHelpers.parseFlexibleDate($0) }
        let name = extractPANName(from: lines, pan: pan)

        var additional: [String: String] = ["PAN": pan]
        if let fatherName = extractFatherName(from: lines, holderName: name) {
            additional["FATHER_NAME"] = fatherName
        }

        let confidence: Float = (name != nil && dobStr != nil) ? 0.92 : (name != nil || dobStr != nil ? 0.80 : 0.70)

        return IDCard(
            documentType: .taxID,
            source: .visualOCR,
            countryCode: "IND",
            fullName: name,
            firstName: name?.split(separator: " ").first.map(String.init),
            lastName: name?.split(separator: " ").dropFirst().last.map(String.init),
            dateOfBirth: dobDate,
            dateOfBirthString: dobDate.map(ProfileParsingHelpers.formatISO) ?? dobStr,
            documentNumber: pan,
            issuingAuthority: "Income Tax Department, Government of India",
            confidence: confidence,
            additionalFields: additional,
            rawPayload: rawText
        )
    }

    private func extractPANName(from lines: [String], pan: String) -> String? {
        // Explicit "Name" label
        for (idx, line) in lines.enumerated() {
            if let labeled = ProfileParsingHelpers.firstCapture(in: line, pattern: #"(?i)^Name\s*[:\-]\s*(.+)$"#) {
                return ProfileParsingHelpers.titleCased(labeled)
            }
            if line.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "name",
               idx + 1 < lines.count {
                return ProfileParsingHelpers.titleCased(lines[idx + 1])
            }
        }

        let ignoredPhrases = [
            "INCOME TAX", "GOVT", "GOVERNMENT", "INDIA", "PERMANENT ACCOUNT",
            "SIGNATURE", "FATHER", "DATE OF BIRTH", pan
        ]

        for line in lines {
            let up = line.uppercased()
            if ignoredPhrases.contains(where: { up.contains($0) }) { continue }
            if line.contains(where: \.isNumber) { continue }
            let words = line.split(whereSeparator: \.isWhitespace)
            if (2...4).contains(words.count), words.allSatisfy({ $0.allSatisfy(\.isLetter) }) {
                return ProfileParsingHelpers.titleCased(line)
            }
        }
        return nil
    }

    private func extractFatherName(from lines: [String], holderName: String?) -> String? {
        for (idx, line) in lines.enumerated() {
            if let labeled = ProfileParsingHelpers.firstCapture(
                in: line,
                pattern: #"(?i)^Father'?s?\s*Name\s*[:\-]\s*(.+)$"#
            ) {
                return ProfileParsingHelpers.titleCased(labeled)
            }
            if line.lowercased().contains("father") && line.lowercased().contains("name"),
               idx + 1 < lines.count {
                let candidate = ProfileParsingHelpers.titleCased(lines[idx + 1])
                if candidate != holderName {
                    return candidate
                }
            }
        }
        return nil
    }

    // MARK: - Aadhaar

    private func isAadhaarContext(_ upperText: String) -> Bool {
        upperText.contains("AADHAAR")
            || upperText.contains("UIDAI")
            || upperText.contains("UNIQUE IDENTIFICATION")
            || upperText.contains("GOVERNMENT OF INDIA")
            || upperText.contains("MERA AADHAAR")
    }

    private func extractAadhaar(from lines: [String], hasAadhaarContext: Bool) -> String? {
        let pattern = #"\b([2-9]\d{3}[\s\-]?\d{4}[\s\-]?\d{4})\b"#
        for line in lines {
            // Skip VID (16 digits)
            let digitsInLine = line.filter(\.isNumber)
            if digitsInLine.count == 16 && line.uppercased().contains("VID") { continue }

            if let match = ProfileParsingHelpers.firstCapture(in: line, pattern: pattern) {
                let digits = match.filter(\.isNumber)
                guard digits.count == 12 else { continue }
                // Accept if Verhoeff checksum passes OR strong Aadhaar authority context is present.
                if verhoeffCheck(digits) || hasAadhaarContext {
                    return "\(digits.prefix(4)) \(digits.dropFirst(4).prefix(4)) \(digits.suffix(4))"
                }
            }
        }
        return nil
    }

    private func buildAadhaarCard(aadhaar: String, lines: [String], rawText: String) -> IDCard {
        let dobStr = extractDOB(from: lines)
        let dobDate = dobStr.flatMap { ProfileParsingHelpers.parseFlexibleDate($0) }
        let sex = extractIndianGender(from: lines)
        let name = extractAadhaarName(from: lines)

        let digits = aadhaar.filter(\.isNumber)
        let checksumValid = verhoeffCheck(digits)
        var confidence: Float = checksumValid ? 0.85 : 0.72
        if name != nil { confidence += 0.05 }
        if dobStr != nil { confidence += 0.05 }

        return IDCard(
            documentType: .nationalID,
            source: .visualOCR,
            countryCode: "IND",
            fullName: name,
            firstName: name?.split(separator: " ").first.map(String.init),
            lastName: name?.split(separator: " ").dropFirst().last.map(String.init),
            dateOfBirth: dobDate,
            dateOfBirthString: dobDate.map(ProfileParsingHelpers.formatISO) ?? dobStr,
            documentNumber: aadhaar,
            issuingAuthority: "UIDAI, Government of India",
            sex: sex,
            confidence: min(confidence, 0.95),
            additionalFields: ["AADHAAR": aadhaar],
            rawPayload: rawText
        )
    }

    private func extractAadhaarName(from lines: [String]) -> String? {
        let ignored = [
            "GOVERNMENT OF INDIA", "UNIQUE IDENTIFICATION", "AADHAAR",
            "UIDAI", "DOB", "YEAR OF BIRTH", "MALE", "FEMALE", "TRANSGENDER", "VID"
        ]
        for line in lines {
            let up = line.uppercased()
            if ignored.contains(where: { up.contains($0) }) { continue }
            if line.contains(where: \.isNumber) || line.contains("/") || line.contains(":") { continue }
            let words = line.split(whereSeparator: \.isWhitespace)
            if (2...4).contains(words.count), words.allSatisfy({ $0.allSatisfy { $0.isLetter || $0 == "." } }) {
                return ProfileParsingHelpers.titleCased(line)
            }
        }
        return nil
    }

    // MARK: - Indian Driving Licence

    private func extractIndianDL(from lines: [String]) -> String? {
        // State code (2 letters) + RTO (2 digits) + Year (4 digits) + 7 digits (e.g. MH1220150012345 or MH-12-2015-0012345)
        let pattern = #"\b([A-Z]{2}[\s\-]?\d{2}[\s\-]?(?:19|20)\d{2}[\s\-]?\d{7})\b"#
        for line in lines {
            if let match = ProfileParsingHelpers.firstCapture(in: line.uppercased(), pattern: pattern) {
                return match
            }
        }
        return nil
    }

    private func buildDrivingLicence(dlNumber: String, lines: [String], rawText: String) -> IDCard {
        let dobStr = extractDOB(from: lines)
        let dobDate = dobStr.flatMap { ProfileParsingHelpers.parseFlexibleDate($0) }
        let expStr = extractLabeledDate(from: lines, labels: ["VALID TILL", "VALIDITY", "EXPIRY", "EXP"])
        let expDate = expStr.flatMap { ProfileParsingHelpers.parseFlexibleDate($0) }
        let name = extractLabeledName(from: lines)

        return IDCard(
            documentType: .driversLicense,
            source: .visualOCR,
            countryCode: "IND",
            fullName: name,
            dateOfBirth: dobDate,
            dateOfBirthString: dobDate.map(ProfileParsingHelpers.formatISO) ?? dobStr,
            expiryDate: expDate,
            expiryDateString: expDate.map(ProfileParsingHelpers.formatISO) ?? expStr,
            documentNumber: dlNumber,
            issuingAuthority: "Transport Department, India",
            confidence: name != nil ? 0.86 : 0.76,
            rawPayload: rawText
        )
    }

    // MARK: - Voter ID (EPIC)

    private func extractVoterEPIC(from lines: [String], fullTextUpper: String) -> String? {
        let hasVoterContext = fullTextUpper.contains("ELECTION COMMISSION")
            || fullTextUpper.contains("ELECTOR")
            || fullTextUpper.contains("VOTER")
            || fullTextUpper.contains("EPIC")
        guard hasVoterContext else { return nil }

        let pattern = #"\b([A-Z]{3}\d{7})\b"#
        for line in lines {
            if let match = ProfileParsingHelpers.firstCapture(in: line.uppercased(), pattern: pattern) {
                return match
            }
        }
        return nil
    }

    private func buildVoterID(epic: String, lines: [String], rawText: String) -> IDCard {
        let dobStr = extractDOB(from: lines)
        let dobDate = dobStr.flatMap { ProfileParsingHelpers.parseFlexibleDate($0) }
        let sex = extractIndianGender(from: lines)
        let name = extractLabeledName(from: lines) ?? extractAadhaarName(from: lines)

        return IDCard(
            documentType: .nationalID,
            source: .visualOCR,
            countryCode: "IND",
            fullName: name,
            dateOfBirth: dobDate,
            dateOfBirthString: dobDate.map(ProfileParsingHelpers.formatISO) ?? dobStr,
            documentNumber: epic,
            issuingAuthority: "Election Commission of India",
            sex: sex,
            confidence: name != nil ? 0.88 : 0.78,
            additionalFields: ["EPIC": epic],
            rawPayload: rawText
        )
    }

    // MARK: - Common Helpers

    private func extractDOB(from lines: [String]) -> String? {
        if let labeled = extractLabeledDate(from: lines, labels: ["DOB", "D.O.B", "DATE OF BIRTH", "BIRTH"]) {
            return labeled
        }
        // Year of Birth fallback on older Aadhaar cards
        for line in lines {
            if let yob = ProfileParsingHelpers.firstCapture(in: line, pattern: #"(?i)Year of Birth\s*[:\-]?\s*(\d{4})"#) {
                return yob
            }
        }
        // Unlabeled dd/mm/yyyy date on PAN card
        for line in lines {
            if let date = ProfileParsingHelpers.firstCapture(in: line, pattern: #"\b(\d{2}[\/\-]\d{2}[\/\-]\d{4})\b"#) {
                return date
            }
        }
        return nil
    }

    private func extractLabeledDate(from lines: [String], labels: [String]) -> String? {
        let datePattern = #"\b(\d{2}[\/\-]\d{2}[\/\-]\d{4}|\d{4}[\/\-]\d{2}[\/\-]\d{2})\b"#
        for line in lines {
            let up = line.uppercased()
            if labels.contains(where: { up.contains($0) }),
               let match = ProfileParsingHelpers.firstCapture(in: line, pattern: datePattern) {
                return match
            }
        }
        return nil
    }

    private func extractLabeledName(from lines: [String]) -> String? {
        for line in lines {
            if let name = ProfileParsingHelpers.firstCapture(in: line, pattern: #"(?i)^Name\s*[:\-]\s*(.+)$"#) {
                return ProfileParsingHelpers.titleCased(name)
            }
        }
        return nil
    }

    private func extractIndianGender(from lines: [String]) -> String? {
        let joined = lines.joined(separator: " ").uppercased()
        if joined.contains("FEMALE") { return "F" }
        if joined.contains("MALE") { return "M" }
        if joined.contains("TRANSGENDER") { return "X" }
        return nil
    }

    /// Validates the 12-digit Aadhaar Verhoeff checksum.
    func verhoeffCheck(_ number: String) -> Bool {
        let d: [[Int]] = [
            [0,1,2,3,4,5,6,7,8,9], [1,2,3,4,0,6,7,8,9,5], [2,3,4,0,1,7,8,9,5,6],
            [3,4,0,1,2,8,9,5,6,7], [4,0,1,2,3,9,5,6,7,8], [5,9,8,7,6,0,4,3,2,1],
            [6,5,9,8,7,1,0,4,3,2], [7,6,5,9,8,2,1,0,4,3], [8,7,6,5,9,3,2,1,0,4],
            [9,8,7,6,5,4,3,2,1,0]
        ]
        let p: [[Int]] = [
            [0,1,2,3,4,5,6,7,8,9], [1,5,7,6,2,8,3,0,9,4], [5,8,0,3,7,9,6,1,4,2],
            [8,9,1,6,0,4,3,5,2,7], [9,4,5,3,1,2,6,8,7,0], [4,2,8,6,5,7,3,9,0,1],
            [2,7,9,3,8,0,6,4,1,5], [7,0,4,6,9,1,3,2,5,8]
        ]
        let digits = number.compactMap(\.wholeNumberValue)
        guard digits.count == 12 else { return false }
        var c = 0
        for (i, digit) in digits.reversed().enumerated() {
            c = d[c][p[i % 8][digit]]
        }
        return c == 0
    }
}
