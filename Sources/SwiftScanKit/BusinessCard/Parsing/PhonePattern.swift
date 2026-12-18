import Foundation

/// Extracts international and domestic phone numbers while filtering out dates, years, and postal codes.
enum PhonePattern {
    // Matches international/US/India/EU phone numbers with optional separators.
    private static let regex = try! NSRegularExpression(
        pattern: #"(?:(?:\+|00)\d{1,3}[\s.\-]?)?(?:\(?\d{1,5}\)?[\s.\-]?)?\d{2,5}(?:[\s.\-]?\d{2,5}){1,3}(?:\s*(?:ext\.?|x|#)\s*\d{1,5})?"#,
        options: [.caseInsensitive]
    )

    private static let dateLikeRegex = try! NSRegularExpression(
        pattern: #"^\d{1,4}[\/\-]\d{1,2}[\/\-]\d{2,4}$"#,
        options: []
    )

    private static let phoneLabelHints = [
        "tel", "telephone", "phone", "ph", "mob", "mobile", "cell", "fax",
        "office", "direct", "work", "whatsapp", "call", "m:", "t:", "p:", "f:"
    ]

    static func extract(from lines: [String]) -> (phones: [String], matchedLineIndices: Set<Int>) {
        var seenDigits = Set<String>()
        var results: [String] = []
        var matchedIndices = Set<Int>()

        for (index, rawLine) in lines.enumerated() {
            // Skip lines that look purely like URLs or email addresses.
            let lower = rawLine.lowercased()
            if lower.contains("@") && !containsPhoneLabel(lower) {
                continue
            }
            if (lower.contains("http://") || lower.contains("https://") || lower.contains("www.")) && !containsPhoneLabel(lower) {
                continue
            }

            let nsLine = rawLine as NSString
            let matches = regex.matches(in: rawLine, options: [], range: NSRange(location: 0, length: nsLine.length))
            var lineMatched = false

            for match in matches {
                let candidate = nsLine.substring(with: match.range)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:-"))

                guard isValidPhoneCandidate(candidate, lineContext: lower) else {
                    continue
                }

                let normalizedKey = canonicalDigits(candidate)
                guard !seenDigits.contains(normalizedKey) else {
                    lineMatched = true
                    continue
                }
                seenDigits.insert(normalizedKey)
                results.append(cleanDisplayPhone(candidate))
                lineMatched = true
            }

            if lineMatched {
                matchedIndices.insert(index)
            }
        }

        return (results, matchedIndices)
    }

    private static func containsPhoneLabel(_ lowerLine: String) -> Bool {
        phoneLabelHints.contains { lowerLine.contains($0) }
    }

    private static func isValidPhoneCandidate(_ candidate: String, lineContext: String) -> Bool {
        let nsCandidate = candidate as NSString
        if dateLikeRegex.firstMatch(in: candidate, range: NSRange(location: 0, length: nsCandidate.length)) != nil {
            return false
        }

        // Ignore extension digits when validating core phone length.
        let corePart = candidate.replacingOccurrences(
            of: #"(?i)\s*(?:ext\.?|x|#)\s*\d+$"#,
            with: "",
            options: .regularExpression
        )

        let digits = corePart.filter(\.isNumber)
        guard (7...15).contains(digits.count) else {
            return false
        }

        // A bare 7-8 digit number without separators or phone label is often a PIN/ZIP/suite/ID.
        let hasFormatting = corePart.contains("+")
            || corePart.contains("-")
            || corePart.contains(" ")
            || corePart.contains("(")
            || corePart.contains(".")

        if digits.count <= 7 && !hasFormatting && !containsPhoneLabel(lineContext) {
            return false
        }

        // Reject street/ZIP numbers like "10001" or "94105-1234" unless explicitly labeled as phone.
        if !containsPhoneLabel(lineContext) && !corePart.hasPrefix("+") {
            let parts = corePart.split(separator: "-")
            if parts.count == 2, parts[0].count == 5, parts[1].count == 4 {
                return false // US ZIP+4
            }
        }

        // Reject sequences with consecutive identical digits across the entire number (e.g., "00000000")
        if Set(digits).count <= 1 {
            return false
        }

        return true
    }

    private static func canonicalDigits(_ phone: String) -> String {
        let stripped = phone.filter { $0.isNumber || $0 == "+" }
        if stripped.hasPrefix("00") {
            return "+" + stripped.dropFirst(2)
        }
        return stripped
    }

    private static func cleanDisplayPhone(_ raw: String) -> String {
        raw.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
