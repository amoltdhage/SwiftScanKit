import Foundation

/// Generic visual OCR profile supporting ICAO Machine Readable Zone (MRZ) lines and key-value labeled IDs.
public struct GenericProfile: IDProfile, Sendable {
    public let name = "GenericProfile"
    public let countryCode: String? = nil

    public init() {}

    public func parse(recognizedText: RecognizedText) throws -> IDCard {
        let lines = recognizedText.lines.map(\.text)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !lines.isEmpty else {
            throw SwiftScanError.noTextFound
        }

        // Route 1: TD3 Passport MRZ (2 lines of 44 chars starting with P<)
        if let mrzCard = parsePassportMRZ(lines: lines, rawText: recognizedText.text) {
            return mrzCard
        }

        // Route 2: Labeled key-value fields
        let fullName = firstValue(in: lines, keys: ["NAME", "FULL NAME", "HOLDER", "GIVEN NAME"])
        let docNumber = firstValue(in: lines, keys: ["ID NO", "ID NUMBER", "DOCUMENT NO", "DOCUMENT NUMBER", "PASSPORT NO", "LICENSE NO", "NO"])
        let dobStr = firstValue(in: lines, keys: ["DOB", "DATE OF BIRTH", "BIRTH DATE", "BIRTH"])
        let expStr = firstValue(in: lines, keys: ["EXP", "EXPIRY", "EXPIRY DATE", "EXPIRATION", "VALID UNTIL"])
        let issStr = firstValue(in: lines, keys: ["ISS", "ISSUE DATE", "ISSUED"])

        let signals = [fullName, docNumber, dobStr, expStr].compactMap { $0 }.count
        guard signals >= 2 else {
            throw SwiftScanError.parsingFailed(
                feature: "IDCardParser",
                reason: "Generic profile requires at least 2 recognizable fields (found \(signals))."
            )
        }

        let dobDate = dobStr.flatMap { ProfileParsingHelpers.parseFlexibleDate($0) }
        let expDate = expStr.flatMap { ProfileParsingHelpers.parseFlexibleDate($0) }
        let issDate = issStr.flatMap { ProfileParsingHelpers.parseFlexibleDate($0) }

        return IDCard(
            documentType: .unknown,
            source: .visualOCR,
            fullName: fullName.map(ProfileParsingHelpers.titleCased),
            dateOfBirth: dobDate,
            dateOfBirthString: dobDate.map(ProfileParsingHelpers.formatISO) ?? dobStr,
            issueDate: issDate,
            issueDateString: issDate.map(ProfileParsingHelpers.formatISO) ?? issStr,
            expiryDate: expDate,
            expiryDateString: expDate.map(ProfileParsingHelpers.formatISO) ?? expStr,
            documentNumber: docNumber,
            confidence: min(0.85, 0.45 + Float(signals) * 0.1),
            rawPayload: recognizedText.text
        )
    }

    private func parsePassportMRZ(lines: [String], rawText: String) -> IDCard? {
        let mrzLines = lines.map { $0.replacingOccurrences(of: " ", with: "").uppercased() }
            .filter { $0.count >= 42 && $0.contains("<") }

        guard mrzLines.count >= 2 else { return nil }
        let line1 = mrzLines[mrzLines.count - 2]
        let line2 = mrzLines[mrzLines.count - 1]
        guard line1.hasPrefix("P<"), line1.count >= 44, line2.count >= 44 else { return nil }

        let country = String(line1.dropFirst(2).prefix(3)).replacingOccurrences(of: "<", with: "")
        let nameSection = String(line1.dropFirst(5))
        let nameParts = nameSection.components(separatedBy: "<<")
        let surname = nameParts.first?.replacingOccurrences(of: "<", with: " ").trimmingCharacters(in: .whitespaces)
        let given = nameParts.dropFirst().first?.replacingOccurrences(of: "<", with: " ").trimmingCharacters(in: .whitespaces)
        let fullName = [given, surname].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")

        let docNum = String(line2.prefix(9)).replacingOccurrences(of: "<", with: "")
        let sexChar = String(line2.dropFirst(20).prefix(1))
        let dobRaw = String(line2.dropFirst(13).prefix(6))
        let expRaw = String(line2.dropFirst(21).prefix(6))

        let dobDate = ProfileParsingHelpers.parseMRZDate(dobRaw, isFutureLikely: false)
        let expDate = ProfileParsingHelpers.parseMRZDate(expRaw, isFutureLikely: true)

        return IDCard(
            documentType: .passport,
            source: .visualOCR,
            countryCode: country.isEmpty ? nil : country,
            fullName: fullName.isEmpty ? nil : ProfileParsingHelpers.titleCased(fullName),
            firstName: given.map(ProfileParsingHelpers.titleCased),
            lastName: surname.map(ProfileParsingHelpers.titleCased),
            dateOfBirth: dobDate,
            dateOfBirthString: dobDate.map(ProfileParsingHelpers.formatISO),
            expiryDate: expDate,
            expiryDateString: expDate.map(ProfileParsingHelpers.formatISO),
            documentNumber: docNum.isEmpty ? nil : docNum,
            sex: (sexChar == "M" || sexChar == "F") ? sexChar : nil,
            confidence: 0.90,
            rawPayload: rawText
        )
    }

    private func firstValue(in lines: [String], keys: [String]) -> String? {
        for line in lines {
            for key in keys {
                let escaped = NSRegularExpression.escapedPattern(for: key)
                if let value = ProfileParsingHelpers.firstCapture(
                    in: line,
                    pattern: "(?i)^\\s*\(escaped)\\s*[:\\-]\\s*(.+)$"
                ) {
                    return value.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
        }
        return nil
    }
}

/// Shared date and string normalization helpers used across visual ID profiles.
enum ProfileParsingHelpers {
    static func firstCapture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let nsText = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: nsText.length)),
              match.numberOfRanges >= 2 else {
            return nil
        }
        let range = match.range(at: 1)
        guard range.location != NSNotFound else { return nil }
        return nsText.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func titleCased(_ text: String) -> String {
        text.lowercased()
            .split(whereSeparator: \.isWhitespace)
            .map { word in
                guard let first = word.first else { return "" }
                return first.uppercased() + word.dropFirst()
            }
            .joined(separator: " ")
    }

    static func parseFlexibleDate(_ raw: String, preferMonthFirst: Bool = false) -> Date? {
        let formats = preferMonthFirst
            ? ["yyyy-MM-dd", "yyyy/MM/dd", "MM/dd/yyyy", "MM-dd-yyyy", "dd/MM/yyyy", "dd-MM-yyyy"]
            : ["yyyy-MM-dd", "yyyy/MM/dd", "dd/MM/yyyy", "dd-MM-yyyy", "MM/dd/yyyy", "MM-dd-yyyy"]
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)

        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: raw.trimmingCharacters(in: .whitespaces)) {
                return date
            }
        }
        return nil
    }

    static func parseMRZDate(_ yymmdd: String, isFutureLikely: Bool) -> Date? {
        guard yymmdd.count == 6, yymmdd.allSatisfy(\.isNumber) else { return nil }
        let yy = Int(yymmdd.prefix(2)) ?? 0
        let century = isFutureLikely ? (yy <= 60 ? 2000 : 1900) : (yy <= 26 ? 2000 : 1900)
        let full = "\(century + yy)\(yymmdd.dropFirst(2))"

        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd"
        return formatter.date(from: full)
    }

    static func formatISO(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
