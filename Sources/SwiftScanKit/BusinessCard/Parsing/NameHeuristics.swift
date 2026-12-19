import Foundation

/// Separates person name, job title, and company name from residual business card lines.
enum NameHeuristics {

    struct ExtractedIdentity: Sendable, Equatable {
        let name: String?
        let nameConfidence: Float
        let title: String?
        let titleConfidence: Float
        let company: String?
        let companyConfidence: Float
    }

    private static let titleKeywords: Set<String> = [
        "ceo", "cto", "cfo", "coo", "cio", "cmo", "cpo", "cro", "vp", "svp", "evp",
        "president", "vice", "director", "manager", "engineer", "developer",
        "architect", "designer", "consultant", "founder", "cofounder", "co-founder",
        "partner", "associate", "analyst", "lead", "head", "chief", "officer",
        "specialist", "coordinator", "executive", "advisor", "scientist",
        "researcher", "attorney", "lawyer", "counsel", "doctor", "physician",
        "professor", "teacher", "sales", "marketing", "product", "operations",
        "software", "ios", "android", "staff", "principal", "senior", "junior",
        "intern", "recruiter", "representative", "accountant", "controller",
        "administrator", "superintendent", "managing", "general", "chairman",
        "freelance", "photographer", "creative", "writer", "editor", "illustrator"
    ]

    private static let companySuffixes: Set<String> = [
        "inc", "llc", "ltd", "llp", "corp", "corporation", "company",
        "pvt", "limited", "gmbh", "sarl", "pty", "plc", "technologies",
        "technology", "solutions", "systems", "group", "studio", "studios",
        "labs", "lab", "agency", "ventures", "partners", "services",
        "enterprises", "bank", "consulting", "software", "digital", "media",
        "holdings", "foundation", "institute", "university", "hospital",
        "clinic", "associates", "international", "global", "industries"
    ]

    private static let namePrefixes: Set<String> = [
        "dr", "mr", "ms", "mrs", "miss", "prof", "sir"
    ]

    private static let nameSuffixes: Set<String> = [
        "jr", "sr", "ii", "iii", "iv", "phd", "md", "mba", "pe", "esq", "cpa"
    ]

    static func extract(
        from lines: [String],
        excluding excludedIndices: Set<Int>,
        emailCompanyHints: [String]
    ) -> ExtractedIdentity {
        var candidates: [(index: Int, text: String)] = []
        var syntheticIndex = lines.count
        for (index, line) in lines.enumerated() where !excludedIndices.contains(index) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count >= 2 else { continue }
            if let splitParts = splitInlineIdentityLine(trimmed) {
                for part in splitParts {
                    candidates.append((syntheticIndex, part))
                    syntheticIndex += 1
                }
            } else {
                candidates.append((index, trimmed))
            }
        }

        guard !candidates.isEmpty else {
            return ExtractedIdentity(name: nil, nameConfidence: 0, title: nil, titleConfidence: 0, company: nil, companyConfidence: 0)
        }

        let totalLines = max(lines.count, 1)

        var titleCandidate: (index: Int, text: String, score: Float)?
        var companyCandidate: (index: Int, text: String, score: Float)?
        var nameCandidate: (index: Int, text: String, score: Float)?

        // Pass 1: Identify strong company lines (suffixes, domain hints, or branding markers).
        for item in candidates {
            let score = companyScore(item.text, lineIndex: item.index, totalLines: totalLines, domainHints: emailCompanyHints)
            if score >= 0.55 {
                if companyCandidate == nil || score > companyCandidate!.score {
                    companyCandidate = (item.index, item.text, score)
                }
            }
        }

        // Pass 2: Identify job title lines.
        for item in candidates {
            let score = titleScore(item.text)
            if score >= 0.55 {
                // Handle "Jane Doe | Senior Engineer" or "Jane Doe - CEO"
                if titleCandidate == nil || score > titleCandidate!.score {
                    titleCandidate = (item.index, item.text, score)
                }
            }
        }

        // Pass 3: Score remaining lines for Person Name.
        for item in candidates {
            if item.index == titleCandidate?.index || item.index == companyCandidate?.index {
                continue
            }
            let score = nameScore(item.text, lineIndex: item.index, totalLines: totalLines, domainHints: emailCompanyHints)
            if score >= 0.5 {
                if nameCandidate == nil || score > nameCandidate!.score {
                    nameCandidate = (item.index, item.text, score)
                }
            }
        }

        // Fallback: If company wasn't explicitly matched, check remaining unused candidate lines.
        if companyCandidate == nil {
            for item in candidates where item.index != nameCandidate?.index && item.index != titleCandidate?.index {
                let fallbackScore = companyFallbackScore(item.text, domainHints: emailCompanyHints)
                if fallbackScore >= 0.45 {
                    companyCandidate = (item.index, item.text, fallbackScore)
                    break
                }
            }
        }

        // Fallback: If name wasn't matched (e.g., card only had a name + company where one looked ambiguous),
        // check if the top unused line looks plausibly like a name.
        if nameCandidate == nil {
            for item in candidates where item.index != titleCandidate?.index && item.index != companyCandidate?.index {
                let score = nameScore(item.text, lineIndex: item.index, totalLines: totalLines, domainHints: emailCompanyHints)
                if score >= 0.35 {
                    nameCandidate = (item.index, item.text, score)
                    break
                }
            }
        }

        return ExtractedIdentity(
            name: nameCandidate?.text,
            nameConfidence: min(0.98, nameCandidate?.score ?? 0),
            title: titleCandidate?.text,
            titleConfidence: min(0.96, titleCandidate?.score ?? 0),
            company: companyCandidate?.text,
            companyConfidence: min(0.96, companyCandidate?.score ?? 0)
        )
    }

    // MARK: - Scoring Helpers

    /// Splits `"Name | Title"` or `"Name — Title"` into separate candidate segments when one segment looks like a title or company.
    private static func splitInlineIdentityLine(_ line: String) -> [String]? {
        let separators = [" | ", " — ", " – ", " • ", " - "]
        for separator in separators where line.contains(separator) {
            let parts = line.components(separatedBy: separator)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { $0.count >= 2 }
            guard parts.count == 2 else { continue }
            let hasTitleOrCompany = parts.contains { part in
                titleScore(part) >= 0.55 || companyScore(part, lineIndex: 0, totalLines: 3, domainHints: []) >= 0.55
            }
            if hasTitleOrCompany {
                return parts
            }
        }
        return nil
    }

    private static func tokens(in text: String) -> [String] {
        // Keep hyphenated titles like "co-founder" intact before splitting non-alphanumerics
        let normalized = text.lowercased().replacingOccurrences(of: "co-founder", with: "cofounder")
        return normalized
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    private static func titleScore(_ text: String) -> Float {
        let lowerTokens = tokens(in: text)
        guard !lowerTokens.isEmpty, lowerTokens.count <= 8 else { return 0 }

        // If it also contains company legal suffix like "Technologies", likely company not title.
        if lowerTokens.contains(where: { companySuffixes.contains($0) }) {
            return 0.1
        }

        let matches = lowerTokens.filter { titleKeywords.contains($0) }.count
        guard matches > 0 else { return 0 }

        var score: Float = 0.55 + Float(matches - 1) * 0.15
        if text.contains("&") || text.contains(",") || text.contains("/") || text.contains("|") {
            score += 0.08
        }
        return min(score, 0.95)
    }

    private static func companyScore(
        _ text: String,
        lineIndex: Int,
        totalLines: Int,
        domainHints: [String]
    ) -> Float {
        let lowerTokens = tokens(in: text)
        guard !lowerTokens.isEmpty, lowerTokens.count <= 8 else { return 0 }

        var score: Float = 0
        if lowerTokens.contains(where: { companySuffixes.contains($0) }) {
            score += 0.72
        }

        let normalizedText = lowerTokens.joined()
        for hint in domainHints where hint.count >= 3 {
            if normalizedText.contains(hint) || lowerTokens.contains(hint) {
                score += 0.65
                break
            }
        }

        // Trade symbols strongly suggest company branding.
        if text.contains("™") || text.contains("®") {
            score += 0.45
        }

        // Single-word ALL CAPS header near top (e.g., "ACME", "STRIPE")
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        if words.count == 1,
           text == text.uppercased(),
           text.count >= 3,
           lineIndex <= 1 {
            score += 0.4
        }

        if lineIndex == 0 && totalLines >= 3 {
            score += 0.05
        }

        return min(score, 0.96)
    }

    private static func companyFallbackScore(_ text: String, domainHints: [String]) -> Float {
        let lowerTokens = tokens(in: text)
        guard !lowerTokens.isEmpty, lowerTokens.count <= 6 else { return 0 }
        if lowerTokens.contains(where: { titleKeywords.contains($0) }) { return 0 }
        if text.filter(\.isNumber).count > 2 { return 0 }

        for hint in domainHints where lowerTokens.contains(hint) {
            return 0.75
        }
        // Only treat an unmarked residual line as a company when we have positive domain hints
        // or multiple remaining non-person organization words
        if !domainHints.isEmpty && lowerTokens.count >= 2 {
            return 0.50
        }
        return 0
    }

    private static func nameScore(
        _ text: String,
        lineIndex: Int,
        totalLines: Int,
        domainHints: [String]
    ) -> Float {
        // Reject lines with digits, @, URLs, or excessive punctuation
        if text.contains(where: \.isNumber) || text.contains("@") || text.contains("/") {
            return 0
        }

        let rawWords = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard (1...5).contains(rawWords.count) else { return 0 }

        let cleanedTokens = tokens(in: text)
        guard !cleanedTokens.isEmpty else { return 0 }

        // Reject if any token is a title keyword or company suffix
        if cleanedTokens.contains(where: { titleKeywords.contains($0) }) {
            return 0.1
        }
        if cleanedTokens.contains(where: { companySuffixes.contains($0) }) {
            return 0.1
        }

        let coreWords = rawWords.filter { word in
            let norm = word.lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            return !namePrefixes.contains(norm) && !nameSuffixes.contains(norm)
        }

        guard (2...4).contains(coreWords.count) else {
            return coreWords.count == 1 ? 0.25 : 0.1
        }

        // Verify words are predominantly alphabetic (ignoring whitespace separators)
        let nonWhitespace = text.filter { !$0.isWhitespace }
        let letterRatio = Float(nonWhitespace.filter(\.isLetter).count) / Float(max(nonWhitespace.count, 1))
        guard letterRatio >= 0.75 else { return 0.15 }

        var score: Float = 0.62

        // Title Case check (e.g., "Amol Dhage" or "Jean-Luc Picard")
        let titleCasedCount = coreWords.filter { word in
            guard let first = word.first else { return false }
            return first.isUppercase && word.dropFirst().contains(where: \.isLowercase)
        }.count

        if titleCasedCount == coreWords.count {
            score += 0.18
        } else if text == text.uppercased() {
            score += 0.08
        }

        // Upper half of card boosts name likelihood
        let relativePosition = Float(lineIndex) / Float(max(totalLines, 1))
        if relativePosition <= 0.55 {
            score += 0.08
        }

        // Slight penalty if it matches company domain hint (more likely company name)
        let joined = cleanedTokens.joined()
        if domainHints.contains(where: { $0.count >= 4 && joined == $0 }) {
            score -= 0.25
        }

        return max(0, min(score, 0.96))
    }
}
