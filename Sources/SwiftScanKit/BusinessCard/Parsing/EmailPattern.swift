import Foundation

/// Extracts normalized email addresses from business card text lines.
enum EmailPattern {
    private static let regex = try! NSRegularExpression(
        pattern: #"(?i)\b[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,24}\b"#,
        options: []
    )

    static func extract(from lines: [String]) -> (emails: [String], matchedLineIndices: Set<Int>) {
        var seen = Set<String>()
        var results: [String] = []
        var matchedIndices = Set<Int>()

        for (index, line) in lines.enumerated() {
            let cleaned = stripCommonPrefixes(line)
            let nsLine = cleaned as NSString
            let matches = regex.matches(in: cleaned, options: [], range: NSRange(location: 0, length: nsLine.length))
            for match in matches {
                let candidate = nsLine.substring(with: match.range).lowercased()
                if !seen.contains(candidate) {
                    seen.insert(candidate)
                    results.append(candidate)
                }
                matchedIndices.insert(index)
            }
        }
        return (results, matchedIndices)
    }

    /// Returns the domain host components useful for company matching (e.g., `"acme"` from `"jane@acme.com"`).
    static func companyHints(from emails: [String]) -> [String] {
        let publicProviders: Set<String> = [
            "gmail", "yahoo", "outlook", "hotmail", "icloud", "me", "mac",
            "protonmail", "proton", "live", "aol", "msn", "zoho", "gmx", "yandex"
        ]
        var hints: [String] = []
        for email in emails {
            guard let atIndex = email.firstIndex(of: "@") else { continue }
            let domain = String(email[email.index(after: atIndex)...])
            let labels = domain.split(separator: ".").map(String.init)
            if let root = labels.first?.lowercased(), !publicProviders.contains(root), root.count >= 2 {
                hints.append(root)
            }
        }
        return hints
    }

    private static func stripCommonPrefixes(_ line: String) -> String {
        line.replacingOccurrences(
            of: #"(?i)^\s*(e-?mail|mail|e)\s*[:\-]\s*"#,
            with: "",
            options: .regularExpression
        )
    }
}
