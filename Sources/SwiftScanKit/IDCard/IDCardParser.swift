import UIKit

/// High-level entry point for parsing identity documents via AAMVA PDF417 barcodes or visual OCR profiles.
public enum IDCardParser {

    /// Route A: Parses a US/Canadian driver's license or state ID PDF417 barcode payload.
    ///
    /// Example:
    /// ```swift
    /// let barcode = try await BarcodeScanner.scan(types: [.pdf417])
    /// let id = try IDCardParser.parse(aamva: barcode.payloadString!)
    /// ```
    public static func parse(aamva payload: String) throws -> IDCard {
        try AAMVAParser.parse(payload)
    }

    /// Route B: Parses a front-of-ID image using OCR and a region-specific `IDCardProfile`.
    public static func parse(
        image: UIImage,
        profile: IDCardProfile = .generic,
        languages: [ScanLanguage] = [.english]
    ) async throws -> IDCard {
        try await VisualIDParser.parse(image: image, profile: profile, languages: languages)
    }

    /// Pure text entry point for visual profile parsing (useful for testing or pre-extracted OCR).
    public static func parse(
        text: String,
        profile: IDCardProfile = .generic
    ) throws -> IDCard {
        try VisualIDParser.parse(text: text, profile: profile)
    }
}
