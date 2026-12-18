import Foundation

/// Extracts mailing/office addresses by scoring street, city/state, postal code, and country signals.
enum AddressHeuristics {

    private static let streetIndicators: Set<String> = [
        "st", "street", "ave", "avenue", "rd", "road", "blvd", "boulevard",
        "ln", "lane", "ct", "court", "way", "pkwy", "parkway",
        "suite", "ste", "floor", "fl", "apt", "unit", "bldg", "building",
        "tower", "plaza", "square", "sq", "sector", "phase", "block",
        "nagar", "marg", "colony", "cross", "main", "highway", "hwy", "po box"
    ]

    private static let countryIndicators: Set<String> = [
        "usa", "united states", "u.s.a.", "india", "uk", "united kingdom",
        "canada", "australia", "germany", "france", "singapore", "uae", "japan"
    ]

    private static let postalCodePatterns = [
        #"\b\d{5}(?:-\d{4})?\b"#,                      // US ZIP
        #"\b[1-9]\d{5}\b"#,                            // India PIN
        #"\b[A-Z]{1,2}\d[A-Z\d]?\s*\d[A-Z]{2}\b"#,     // UK postcode
        #"\b[A-Z]\d[A-Z]\s*\d[A-Z]\d\b"#               // Canada postcode
    ]

    private static let cityStateZipRegex = try! NSRegularExpression(
        pattern: #"\b[A-Za-z][A-Za-z .\-]+,\s*[A-Z]{2,3}\s+\d{5}(?:-\d{4})?\b"#,
        options: []
    )

    static func extract(
        from lines: [String],
        excluding excludedIndices: Set<Int>
    ) -> (address: String?, confidence: Float, matchedLineIndices: Set<Int>) {
        var lineScores: [(index: Int, score: Int)] = []

        for (index, line) in lines.enumerated() where !excludedIndices.contains(index) {
            let score = addressScore(for: line)
            if score >= 2 {
                lineScores.append((index, score))
            }
        }

        guard !lineScores.isEmpty else {
            return (nil, 0, [])
        }

        // Group contiguous or near-contiguous address lines (allow 1-gap if sandwiched between two strong address lines).
        let sorted = lineScores.sorted { $0.index < $1.index }
        var bestCluster: [(index: Int, score: Int)] = []
        var currentCluster: [(index: Int, score: Int)] = [sorted[0]]

        for item in sorted.dropFirst() {
            if let last = currentCluster.last, item.index - last.index <= 2 {
                currentCluster.append(item)
            } else {
                if clusterWeight(currentCluster) > clusterWeight(bestCluster) {
                    bestCluster = currentCluster
                }
                currentCluster = [item]
            }
        }
        if clusterWeight(currentCluster) > clusterWeight(bestCluster) {
            bestCluster = currentCluster
        }

        guard !bestCluster.isEmpty else {
            return (nil, 0, [])
        }

        // Expand slightly to include an adjacent city/country line right after a street line.
        let minIdx = bestCluster.first!.index
        var maxIdx = bestCluster.last!.index
        if maxIdx + 1 < lines.count,
           !excludedIndices.contains(maxIdx + 1),
           addressScore(for: lines[maxIdx + 1]) >= 1 {
            maxIdx += 1
        }

        var selectedIndices = Set<Int>()
        var collectedLines: [String] = []
        for idx in minIdx...maxIdx where !excludedIndices.contains(idx) {
            let trimmed = stripAddressPrefix(lines[idx])
            if !trimmed.isEmpty {
                collectedLines.append(trimmed)
                selectedIndices.insert(idx)
            }
        }

        guard !collectedLines.isEmpty else {
            return (nil, 0, [])
        }

        let totalScore = clusterWeight(bestCluster)
        let confidence = min(0.95, 0.55 + Float(totalScore) * 0.08)
        return (collectedLines.joined(separator: ", "), confidence, selectedIndices)
    }

    private static func clusterWeight(_ cluster: [(index: Int, score: Int)]) -> Int {
        cluster.reduce(0) { $0 + $1.score }
    }

    private static func addressScore(for line: String) -> Int {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        let lower = trimmed.lowercased()
        let tokens = lower
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }

        var score = 0

        if lower.hasPrefix("address:") || lower.hasPrefix("office:") || lower.hasPrefix("hq:") {
            score += 3
        }

        if tokens.contains(where: { streetIndicators.contains($0) }) {
            score += 2
        } else if tokens.dropFirst().contains(where: { $0 == "dr" || $0 == "drive" }) {
            // Only treat "dr" as "Drive" when it follows a street name, never as a leading "Dr." title
            score += 2
        }

        if countryIndicators.contains(where: { lower.contains($0) }) {
            score += 2
        }

        let nsLine = trimmed as NSString
        if cityStateZipRegex.firstMatch(in: trimmed, range: NSRange(location: 0, length: nsLine.length)) != nil {
            score += 3
        } else if postalCodePatterns.contains(where: { trimmed.range(of: $0, options: .regularExpression) != nil }) {
            score += 2
        }

        // Comma-separated city/state/pin fragments with numbers are strong address signals.
        if trimmed.contains(",") && trimmed.contains(where: \.isNumber) {
            score += 1
        }

        // Starting with street number (e.g. "742 Evergreen Terrace")
        if let first = tokens.first, first.allSatisfy(\.isNumber), tokens.count >= 3 {
            score += 1
        }

        return score
    }

    private static func stripAddressPrefix(_ line: String) -> String {
        line.replacingOccurrences(
            of: #"(?i)^\s*(?:address|addr|office|location)\s*[:\-]\s*"#,
            with: "",
            options: .regularExpression
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
