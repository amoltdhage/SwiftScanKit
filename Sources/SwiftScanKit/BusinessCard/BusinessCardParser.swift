import UIKit

/// Extracts structured contact fields from business card photos or OCR text.
public enum BusinessCardParser {

    /// Runs OCR on `image` and parses the resulting text into a `BusinessCard`.
    public static func parse(
        image: UIImage,
        languages: [ScanLanguage] = [.english]
    ) async throws -> BusinessCard {
        let recognized = try await TextRecognizer.recognize(in: image, languages: languages)
        return try parse(recognizedText: recognized)
    }

    /// Parses structured OCR output into a `BusinessCard`.
    public static func parse(recognizedText: RecognizedText) throws -> BusinessCard {
        let lines = recognizedText.lines.map(\.text)
        return try parse(lines: lines, rawText: recognizedText.text)
    }

    /// Pure text entry point for parsing business card content without requiring an image.
    public static func parse(text: String) throws -> BusinessCard {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return try parse(lines: lines, rawText: text)
    }

    // MARK: - Multi-Pass Pipeline

    private static func parse(lines: [String], rawText: String) throws -> BusinessCard {
        let cleanedLines = lines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !cleanedLines.isEmpty else {
            throw SwiftScanError.noTextFound
        }

        // Pass 1: Structured deterministic patterns (email, phone, URL)
        let emailResult = EmailPattern.extract(from: cleanedLines)
        let phoneResult = PhonePattern.extract(from: cleanedLines)
        let urlResult = URLPattern.extract(from: cleanedLines)

        var consumed = emailResult.matchedLineIndices
            .union(phoneResult.matchedLineIndices)
            .union(urlResult.matchedLineIndices)

        // Pass 2: Address clustering
        let addressResult = AddressHeuristics.extract(from: cleanedLines, excluding: consumed)
        consumed.formUnion(addressResult.matchedLineIndices)

        // Pass 3: Name, job title, and company separation
        let emailCompanyHints = EmailPattern.companyHints(from: emailResult.emails)
        let identity = NameHeuristics.extract(
            from: cleanedLines,
            excluding: consumed,
            emailCompanyHints: emailCompanyHints
        )

        let confidence = BusinessCardConfidence(
            name: identity.nameConfidence,
            title: identity.titleConfidence,
            company: identity.companyConfidence,
            emails: emailResult.emails.isEmpty ? 0 : 0.98,
            phones: phoneResult.phones.isEmpty ? 0 : 0.95,
            websites: urlResult.websites.isEmpty ? 0 : 0.95,
            address: addressResult.confidence
        )

        let card = BusinessCard(
            name: identity.name,
            title: identity.title,
            company: identity.company,
            phones: phoneResult.phones,
            emails: emailResult.emails,
            websites: urlResult.websites,
            address: addressResult.address,
            rawText: rawText,
            confidence: confidence
        )

        if card.name == nil &&
            card.company == nil &&
            card.emails.isEmpty &&
            card.phones.isEmpty &&
            card.websites.isEmpty &&
            card.address == nil {
            throw SwiftScanError.parsingFailed(
                feature: "BusinessCardParser",
                reason: "Could not identify any contact fields from the recognized text."
            )
        }

        return card
    }
}
