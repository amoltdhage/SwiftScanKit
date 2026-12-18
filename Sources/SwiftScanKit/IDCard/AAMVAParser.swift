import Foundation

/// Parses US and Canadian driver's license & state ID PDF417 barcode strings conforming to the AAMVA DL/ID standard.
public enum AAMVAParser {

    /// Known standard AAMVA 3-letter data element codes across versions 01 through 10+.
    public static let standardElementCodes: Set<String> = [
        "DCA", "DCB", "DCD", "DBA", "DBB", "DBC", "DBD", "DBE", "DBF", "DBG",
        "DBH", "DBI", "DBJ", "DBK", "DBL", "DBM", "DBN", "DBO", "DBP", "DBQ",
        "DBR", "DBS", "DAA", "DAB", "DAC", "DAD", "DAE", "DAF", "DAG", "DAH",
        "DAI", "DAJ", "DAK", "DAL", "DAM", "DAN", "DAO", "DAP", "DAQ", "DAR",
        "DAS", "DAT", "DAU", "DAV", "DAW", "DAX", "DAY", "DAZ", "DCG", "DCH",
        "DCI", "DCJ", "DCK", "DCL", "DCM", "DCN", "DCO", "DCP", "DCQ", "DCR",
        "DCS", "DCT", "DCU", "DDA", "DDB", "DDC", "DDD", "DDE", "DDF", "DDG",
        "DDH", "DDI", "DDJ", "DDK", "DDL"
    ]

    /// Parses a raw AAMVA PDF417 barcode payload into an `IDCard`.
    public static func parse(_ payload: String) throws -> IDCard {
        let normalized = normalizePayload(payload)
        guard !normalized.isEmpty else {
            throw SwiftScanError.parsingFailed(feature: "AAMVAParser", reason: "Empty barcode payload.")
        }

        guard let headerRange = normalized.range(of: "ANSI ") ?? normalized.range(of: "AAMVA") else {
            throw SwiftScanError.parsingFailed(
                feature: "AAMVAParser",
                reason: "Missing AAMVA ANSI header identifier."
            )
        }

        let headerStart = normalized.distance(from: normalized.startIndex, to: headerRange.lowerBound)
        let afterHeaderTag = String(normalized[headerRange.upperBound...])

        // Header format after "ANSI ":
        // IIN (6) + AAMVAVersion (2) + JurisdictionVersion (2) + NumberOfEntries (2)
        let headerDigits = afterHeaderTag.prefix(12)
        guard headerDigits.count >= 10 else {
            throw SwiftScanError.parsingFailed(feature: "AAMVAParser", reason: "Truncated AAMVA header.")
        }

        let iin = String(headerDigits.prefix(6))
        let aamvaVersion = Int(headerDigits.dropFirst(6).prefix(2)) ?? 0
        let entryCount = Int(headerDigits.dropFirst(10).prefix(2)) ?? 1

        // Parse subfile designators (e.g., "DL", "ID", "ZC")
        let subfileTableStart = afterHeaderTag.dropFirst(12)
        var detectedSubfileTypes: [String] = []
        var subfileSlices: [(type: String, content: String)] = []

        let utf8Bytes = Array(normalized.utf8)
        for idx in 0..<max(entryCount, 1) {
            let entryOffset = idx * 10
            guard subfileTableStart.count >= entryOffset + 10 else { break }
            let entryStartIdx = subfileTableStart.index(subfileTableStart.startIndex, offsetBy: entryOffset)
            let entryEndIdx = subfileTableStart.index(entryStartIdx, offsetBy: 10)
            let entry = String(subfileTableStart[entryStartIdx..<entryEndIdx])
            let subfileType = String(entry.prefix(2))
            let offsetStr = String(entry.dropFirst(2).prefix(4))
            let lengthStr = String(entry.dropFirst(6).prefix(4))
            detectedSubfileTypes.append(subfileType)

            if let offset = Int(offsetStr),
               let length = Int(lengthStr),
               offset >= headerStart,
               offset + length <= utf8Bytes.count,
               length > 2 {
                let sliceBytes = Array(utf8Bytes[offset..<(offset + length)])
                if let sliceText = String(bytes: sliceBytes, encoding: .utf8) {
                    subfileSlices.append((subfileType, sliceText))
                }
            }
        }

        // Extract all element key-value pairs cleanly from subfile slices or fallback line scan.
        var fields: [String: String] = [:]
        if !subfileSlices.isEmpty {
            for (_, content) in subfileSlices {
                extractElements(from: content, into: &fields)
            }
        }

        // Fallback/supplemental scan across the entire payload if subfile offsets were shifted or zeroed.
        if fields["DAQ"] == nil && fields["DCS"] == nil && fields["DAA"] == nil {
            let bodyStartOffset = 5 + 12 + (max(entryCount, 1) * 10)
            if afterHeaderTag.count > 12 {
                let fullAfterAnsi = String(normalized[headerRange.lowerBound...])
                if fullAfterAnsi.count > bodyStartOffset {
                    let bodyIdx = fullAfterAnsi.index(fullAfterAnsi.startIndex, offsetBy: bodyStartOffset)
                    extractElements(from: String(fullAfterAnsi[bodyIdx...]), into: &fields)
                }
            }
            if fields["DAQ"] == nil && fields["DCS"] == nil && fields["DAA"] == nil {
                extractElements(from: normalized, into: &fields)
            }
        }

        guard !fields.isEmpty else {
            throw SwiftScanError.parsingFailed(
                feature: "AAMVAParser",
                reason: "No AAMVA data elements could be extracted."
            )
        }

        // Must contain at least a document number or name field to avoid silent false positives.
        guard fields["DAQ"] != nil || fields["DCS"] != nil || fields["DAA"] != nil || fields["DAC"] != nil else {
            throw SwiftScanError.parsingFailed(
                feature: "AAMVAParser",
                reason: "Payload is missing core identity fields (DAQ/DCS/DAC/DAA)."
            )
        }

        let documentType: IDDocumentType = if detectedSubfileTypes.contains("ID") || normalized.contains("\nIDDAQ") {
            .stateID
        } else if detectedSubfileTypes.contains("DL") || fields["DCA"] != nil || fields["DAQ"] != nil {
            .driversLicense
        } else {
            .unknown
        }

        let country = clean(fields["DCG"]) ?? inferCountry(fromIIN: iin, state: fields["DAJ"])
        let (firstName, middleName, lastName, fullName) = resolveNames(from: fields)

        let rawDOB = clean(fields["DBB"])
        let rawIssue = clean(fields["DBD"])
        let rawExpiry = clean(fields["DBA"])

        let dobDate = rawDOB.flatMap { parseAAMVADate($0, countryCode: country, aamvaVersion: aamvaVersion) }
        let issueDate = rawIssue.flatMap { parseAAMVADate($0, countryCode: country, aamvaVersion: aamvaVersion) }
        let expiryDate = rawExpiry.flatMap { parseAAMVADate($0, countryCode: country, aamvaVersion: aamvaVersion) }

        let street = [clean(fields["DAG"]), clean(fields["DAH"])]
            .compactMap { $0 }
            .joined(separator: ", ")
        let city = clean(fields["DAI"])
        let state = clean(fields["DAJ"])
        let postal = clean(fields["DAK"]).map(formatPostalCode)

        let address: IDAddress? = (street.isEmpty && city == nil && state == nil && postal == nil)
            ? nil
            : IDAddress(
                street: street.isEmpty ? nil : street,
                city: city,
                state: state,
                postalCode: postal,
                country: country
            )

        var metadata = fields
        metadata["IIN"] = iin
        metadata["AAMVA_VERSION"] = String(format: "%02d", aamvaVersion)

        return IDCard(
            documentType: documentType,
            source: .aamvaBarcode,
            countryCode: country,
            fullName: fullName,
            firstName: firstName,
            middleName: middleName,
            lastName: lastName,
            dateOfBirth: dobDate,
            dateOfBirthString: rawDOB.map { formatDateDisplay($0, parsed: dobDate) },
            issueDate: issueDate,
            issueDateString: rawIssue.map { formatDateDisplay($0, parsed: issueDate) },
            expiryDate: expiryDate,
            expiryDateString: rawExpiry.map { formatDateDisplay($0, parsed: expiryDate) },
            documentNumber: clean(fields["DAQ"]),
            issuingAuthority: state ?? inferAuthority(fromIIN: iin),
            address: address,
            sex: mapSex(clean(fields["DBC"])),
            eyeColor: clean(fields["DAY"]),
            hairColor: clean(fields["DAZ"]),
            height: clean(fields["DAU"]),
            weight: clean(fields["DAW"]),
            vehicleClass: clean(fields["DCA"]),
            restrictions: clean(fields["DCB"]),
            endorsements: clean(fields["DCD"]),
            confidence: 1.0,
            additionalFields: metadata,
            rawPayload: payload
        )
    }

    // MARK: - Helpers

    private static func normalizePayload(_ payload: String) -> String {
        payload
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private static func extractElements(from text: String, into fields: inout [String: String]) {
        let lines = text.components(separatedBy: CharacterSet(charactersIn: "\n\u{001E}\u{001D}"))
        for var rawLine in lines {
            rawLine = rawLine.trimmingCharacters(in: CharacterSet.controlCharacters)
            guard rawLine.count >= 3 else { continue }

            // Strip leading ANSI header + subfile directory if still attached to the first data line
            if rawLine.hasPrefix("ANSI "),
               let subfileMatch = rawLine.range(of: #"(?:DL|ID)D[A-Z]{2}"#, options: .regularExpression) {
                rawLine = String(rawLine[subfileMatch.lowerBound...])
            }

            // Subfile headers often start directly with "DL" or "ID" concatenated to the first element (e.g. "DLDCA...")
            if (rawLine.hasPrefix("DL") || rawLine.hasPrefix("ID")) && rawLine.count >= 5 {
                let candidateAfterSubfile = String(rawLine.dropFirst(2).prefix(3))
                if standardElementCodes.contains(candidateAfterSubfile) || candidateAfterSubfile.hasPrefix("D") || candidateAfterSubfile.hasPrefix("Z") {
                    rawLine = String(rawLine.dropFirst(2))
                }
            }

            let code = String(rawLine.prefix(3))
            let isElementCode = standardElementCodes.contains(code)
                || (code.hasPrefix("Z") && code.allSatisfy { $0.isUppercase || $0.isNumber })

            guard isElementCode else { continue }
            let value = String(rawLine.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty && value.uppercased() != "NONE" {
                fields[code] = value
            }
        }
    }

    private static func clean(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.uppercased() != "NONE" else { return nil }
        return trimmed
    }

    private static func resolveNames(from fields: [String: String]) -> (String?, String?, String?, String?) {
        var first = clean(fields["DAC"]) ?? clean(fields["DCT"])
        var middle = clean(fields["DAD"])
        var last = clean(fields["DCS"]) ?? clean(fields["DAB"])

        // Older AAMVA v1/v2 often uses DAA = "LAST,FIRST,MIDDLE" or "FIRST MIDDLE LAST"
        if first == nil, last == nil, let daa = clean(fields["DAA"]) {
            if daa.contains(",") {
                let parts = daa.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                if parts.count >= 1 { last = parts[0] }
                if parts.count >= 2 { first = parts[1] }
                if parts.count >= 3 { middle = parts[2] }
            } else {
                let parts = daa.split(whereSeparator: \.isWhitespace).map(String.init)
                if parts.count == 2 {
                    first = parts[0]
                    last = parts[1]
                } else if parts.count >= 3 {
                    first = parts.first
                    last = parts.last
                    middle = parts.dropFirst().dropLast().joined(separator: " ")
                } else {
                    first = daa
                }
            }
        }

        let joined = [first, middle, last]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        let fullName = joined.isEmpty ? clean(fields["DAA"]) : joined
        return (first, middle, last, fullName)
    }

    private static func parseAAMVADate(
        _ raw: String,
        countryCode: String?,
        aamvaVersion: Int
    ) -> Date? {
        let digits = raw.filter(\.isNumber)
        guard digits.count == 8 else { return nil }

        let firstFour = Int(digits.prefix(4)) ?? 0
        let firstTwo = Int(digits.prefix(2)) ?? 0

        // Determine CCYYMMDD vs MMDDCCYY safely
        let isYearFirst: Bool
        if (1900...2100).contains(firstFour) && firstTwo >= 19 {
            isYearFirst = true
        } else if countryCode == "CAN" || aamvaVersion == 1 {
            isYearFirst = (1900...2100).contains(firstFour)
        } else {
            isYearFirst = false
        }

        let format = isYearFirst ? "yyyyMMdd" : "MMddyyyy"
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = format
        return formatter.date(from: digits)
    }

    private static func formatDateDisplay(_ raw: String, parsed: Date?) -> String {
        guard let parsed else { return raw }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: parsed)
    }

    private static func formatPostalCode(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // Trim trailing 0000 in 9-digit US ZIPs if unused (e.g., "941050000" -> "94105")
        if trimmed.count == 9, trimmed.allSatisfy(\.isNumber), trimmed.hasSuffix("0000") {
            return String(trimmed.prefix(5))
        }
        return trimmed
    }

    private static func mapSex(_ raw: String?) -> String? {
        guard let raw else { return nil }
        switch raw.uppercased() {
        case "1", "M": return "M"
        case "2", "F": return "F"
        case "9", "X": return "X"
        default: return raw
        }
    }

    private static func inferCountry(fromIIN iin: String, state: String?) -> String? {
        let canadianProvinces: Set<String> = [
            "AB", "BC", "MB", "NB", "NL", "NS", "NT", "NU", "ON", "PE", "QC", "SK", "YT"
        ]
        if let state = state?.uppercased(), canadianProvinces.contains(state) {
            return "CAN"
        }
        return "USA"
    }

    private static func inferAuthority(fromIIN iin: String) -> String? {
        let knownIINs: [String: String] = [
            "636014": "CA",
            "636010": "FL",
            "636015": "TX",
            "636001": "NY",
            "636035": "IL",
            "636045": "WA",
            "636026": "AZ",
            "636012": "ON"
        ]
        return knownIINs[iin]
    }
}
