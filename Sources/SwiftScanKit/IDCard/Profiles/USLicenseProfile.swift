import Foundation

/// Visual OCR profile for US Driver's Licenses and State Identification Cards.
public struct USLicenseProfile: IDProfile, Sendable {
    public let name = "USLicenseProfile"
    public let countryCode: String? = "USA"

    public init() {}

    public func parse(recognizedText: RecognizedText) throws -> IDCard {
        let lines = recognizedText.lines.map(\.text)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !lines.isEmpty else {
            throw SwiftScanError.noTextFound
        }

        let fullText = recognizedText.text
        let upperText = fullText.uppercased()

        let docType: IDDocumentType = upperText.contains("IDENTIFICATION CARD") || upperText.contains("STATE ID")
            ? .stateID
            : .driversLicense

        let documentNumber = extractDocumentNumber(from: lines)
        let dobStr = extractLabeledDate(in: lines, labels: ["DOB", "BIRTH", "4B", "DATE OF BIRTH"])
        let expStr = extractLabeledDate(in: lines, labels: ["EXP", "EXPIRES", "4B EXP", "4B", "EXPIRATION"])
        let issStr = extractLabeledDate(in: lines, labels: ["ISS", "ISSUED", "4A"])

        let (firstName, lastName, fullName) = extractName(from: lines)
        let sex = extractSex(from: lines)
        let state = extractUSState(from: lines)
        let address = extractAddress(from: lines, state: state)

        let dobDate = dobStr.flatMap { ProfileParsingHelpers.parseFlexibleDate($0, preferMonthFirst: true) }
        let issDate = issStr.flatMap { ProfileParsingHelpers.parseFlexibleDate($0, preferMonthFirst: true) }
        let expDate = expStr.flatMap { ProfileParsingHelpers.parseFlexibleDate($0, preferMonthFirst: true) }

        // Conservative confidence gate: must have at least two meaningful identity signals (or doc number + name/DOB).
        var signals = 0
        if documentNumber != nil { signals += 1 }
        if fullName != nil { signals += 1 }
        if dobStr != nil { signals += 1 }
        if expStr != nil { signals += 1 }

        guard signals >= 2 else {
            throw SwiftScanError.parsingFailed(
                feature: "IDCardParser",
                reason: "Insufficient US license fields recognized visually (found \(signals) signals)."
            )
        }

        let confidence = min(0.92, 0.45 + Float(signals) * 0.12)

        return IDCard(
            documentType: docType,
            source: .visualOCR,
            countryCode: "USA",
            fullName: fullName,
            firstName: firstName,
            middleName: nil,
            lastName: lastName,
            dateOfBirth: dobDate,
            dateOfBirthString: dobDate.map(ProfileParsingHelpers.formatISO) ?? dobStr,
            issueDate: issDate,
            issueDateString: issDate.map(ProfileParsingHelpers.formatISO) ?? issStr,
            expiryDate: expDate,
            expiryDateString: expDate.map(ProfileParsingHelpers.formatISO) ?? expStr,
            documentNumber: documentNumber,
            issuingAuthority: state,
            address: address,
            sex: sex,
            confidence: confidence,
            additionalFields: state.map { ["STATE": $0] } ?? [:],
            rawPayload: fullText
        )
    }

    private func extractDocumentNumber(from lines: [String]) -> String? {
        let patterns = [
            #"(?i)\b(?:DLN?|LIC(?:ENSE)?|ID\s*(?:NO|NUM|#)?|4d)\s*[:\-]\s*([A-Z0-9\-]{6,16})\b"#,
            #"(?i)\b(?:DLN?|LIC(?:ENSE)?|ID\s*(?:NO|NUM|#)|4d)\s+(?=[A-Z0-9\-]*\d)([A-Z0-9\-]{6,16})\b"#,
            #"\b([A-Z]\d{7,12})\b"#,
            #"\b(\d{2}-\d{3}-\d{4})\b"#
        ]
        for line in lines {
            for pattern in patterns {
                if let match = ProfileParsingHelpers.firstCapture(in: line, pattern: pattern) {
                    return match.uppercased()
                }
            }
        }
        return nil
    }

    private func extractLabeledDate(in lines: [String], labels: [String]) -> String? {
        let datePattern = #"\b(\d{2}[\/\-]\d{2}[\/\-]\d{4}|\d{4}[\/\-]\d{2}[\/\-]\d{2})\b"#
        for (index, line) in lines.enumerated() {
            let upper = line.uppercased()
            // Avoid matching "EXP" on a "DOB" search if "4B" appears in both
            if labels.contains("DOB") && upper.contains("EXP") && !upper.contains("DOB") {
                continue
            }
            if labels.contains("EXP") && upper.contains("DOB") && !upper.contains("EXP") {
                continue
            }
            if labels.contains(where: { upper.contains($0) }) {
                if let match = ProfileParsingHelpers.firstCapture(in: line, pattern: datePattern) {
                    return match
                }
                if index + 1 < lines.count,
                   let nextMatch = ProfileParsingHelpers.firstCapture(in: lines[index + 1], pattern: datePattern) {
                    return nextMatch
                }
            }
        }
        return nil
    }

    private func extractName(from lines: [String]) -> (String?, String?, String?) {
        // Check AAMVA numbered lines (1 = Last, 2 = First/Middle) or FN / LN labels
        var last: String?
        var first: String?

        for line in lines {
            if let ln = ProfileParsingHelpers.firstCapture(in: line, pattern: #"(?i)^(?:LN|1)\s*[:.\-]?\s*([A-Z][A-Z '\-]{1,30})$"#) {
                last = ProfileParsingHelpers.titleCased(ln)
            } else if let fn = ProfileParsingHelpers.firstCapture(in: line, pattern: #"(?i)^(?:FN|2)\s*[:.\-]?\s*([A-Z][A-Z '\-]{1,30})$"#) {
                first = ProfileParsingHelpers.titleCased(fn)
            } else if let full = ProfileParsingHelpers.firstCapture(in: line, pattern: #"(?i)^(?:NAME)\s*[:\-]\s*([A-Za-z][A-Za-z .'\-]{3,50})$"#) {
                let parts = full.split(whereSeparator: \.isWhitespace).map(String.init)
                if parts.count >= 2 {
                    return (parts.first, parts.last, ProfileParsingHelpers.titleCased(full))
                }
                return (full, nil, ProfileParsingHelpers.titleCased(full))
            }
        }

        if let first, let last {
            return (first, last, "\(first) \(last)")
        }

        // Heuristic fallback: uppercase 2-3 word name line free of digits & headers
        let ignoredWords: Set<String> = [
            "DRIVER", "LICENSE", "IDENTIFICATION", "CARD", "CALIFORNIA", "TEXAS",
            "NEW YORK", "FLORIDA", "USA", "CLASS", "RESTR", "END", "SEX", "HGT", "WGT", "EYES"
        ]
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.contains(where: \.isNumber) || trimmed.contains(":") { continue }
            let words = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
            guard (2...3).contains(words.count) else { continue }
            if words.contains(where: { ignoredWords.contains($0.uppercased()) }) { continue }
            if words.allSatisfy({ $0.allSatisfy { $0.isLetter || $0 == "-" || $0 == "'" } }) {
                let tc = ProfileParsingHelpers.titleCased(trimmed)
                let tcParts = tc.split(whereSeparator: \.isWhitespace).map(String.init)
                return (tcParts.first, tcParts.last, tc)
            }
        }

        return (nil, nil, nil)
    }

    private func extractSex(from lines: [String]) -> String? {
        for line in lines {
            if let sex = ProfileParsingHelpers.firstCapture(in: line, pattern: #"(?i)\bSEX\s*[:\-]?\s*([MFX])\b"#) {
                return sex.uppercased()
            }
        }
        return nil
    }

    private func extractUSState(from lines: [String]) -> String? {
        let joined = lines.joined(separator: " ")
        return ProfileParsingHelpers.firstCapture(
            in: joined,
            pattern: #",\s*(AL|AK|AZ|AR|CA|CO|CT|DE|FL|GA|HI|ID|IL|IN|IA|KS|KY|LA|ME|MD|MA|MI|MN|MS|MO|MT|NE|NV|NH|NJ|NM|NY|NC|ND|OH|OK|OR|PA|RI|SC|SD|TN|TX|UT|VT|VA|WA|WV|WI|WY|DC)\s+\d{5}"#
        )
    }

    private func extractAddress(from lines: [String], state: String?) -> IDAddress? {
        for (idx, line) in lines.enumerated() {
            if let match = ProfileParsingHelpers.firstCapture(
                in: line,
                pattern: #"^([A-Za-z .\-]+),\s*([A-Z]{2})\s+(\d{5}(?:-\d{4})?)$"#
            ), !match.isEmpty {
                let comps = line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                let city = comps.first
                let stateZip = comps.dropFirst().first?.split(separator: " ").map(String.init) ?? []
                let street = idx > 0 ? lines[idx - 1] : nil
                return IDAddress(
                    street: street,
                    city: city,
                    state: stateZip.first ?? state,
                    postalCode: stateZip.dropFirst().first,
                    country: "USA"
                )
            }
        }
        return nil
    }
}
