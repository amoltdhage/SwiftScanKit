import Foundation

/// Extracts website URLs and domain names from business card lines without confusing email domains.
enum URLPattern {
    private static let explicitURLRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(?:https?://|www\.)[a-z0-9\-]+(?:\.[a-z0-9\-]+)+(?:/[^\s,;]*)?"#,
        options: []
    )

    private static let bareDomainRegex = try! NSRegularExpression(
        pattern: #"(?i)(?<![@\w.])\b[a-z0-9\-]{2,63}\.(?:co\.uk|co\.in|co\.jp|com\.au|com|org|net|io|co|ai|dev|app|tech|studio|design|agency|consulting|in|uk|de|ca|au|eu|me|us|biz|info)\b(?:/[^\s,;]*)?"#,
        options: []
    )

    static func extract(from lines: [String]) -> (websites: [String], matchedLineIndices: Set<Int>) {
        var seen = Set<String>()
        var results: [String] = []
        var matchedIndices = Set<Int>()

        for (index, line) in lines.enumerated() {
            // Strip email spans first so `@example.com` isn't treated as a website.
            let withoutEmails = line.replacingOccurrences(
                of: #"(?i)\b[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,24}\b"#,
                with: " ",
                options: .regularExpression
            )
            let cleaned = withoutEmails.replacingOccurrences(
                of: #"(?i)^\s*(?:web|website|site|url|w)\s*[:\-]\s*"#,
                with: "",
                options: .regularExpression
            )

            let nsLine = cleaned as NSString
            let range = NSRange(location: 0, length: nsLine.length)

            var candidates: [String] = []
            for match in explicitURLRegex.matches(in: cleaned, range: range) {
                candidates.append(nsLine.substring(with: match.range))
            }
            if candidates.isEmpty {
                for match in bareDomainRegex.matches(in: cleaned, range: range) {
                    candidates.append(nsLine.substring(with: match.range))
                }
            }

            if !candidates.isEmpty {
                matchedIndices.insert(index)
                for candidate in candidates {
                    let trimmed = candidate.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:)"))
                    let key = trimmed.lowercased()
                    if !seen.contains(key) {
                        seen.insert(key)
                        results.append(trimmed)
                    }
                }
            }
        }

        return (results, matchedIndices)
    }
}
