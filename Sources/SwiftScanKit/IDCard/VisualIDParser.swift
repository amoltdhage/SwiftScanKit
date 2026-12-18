import UIKit

/// Visual OCR fallback pipeline delegating to a configured `IDProfile`.
public enum VisualIDParser {

    /// Runs OCR on `image` and parses it using `profile`.
    public static func parse(
        image: UIImage,
        profile: IDCardProfile = .generic,
        languages: [ScanLanguage] = [.english]
    ) async throws -> IDCard {
        let recognized = try await TextRecognizer.recognize(in: image, languages: languages)
        return try parse(recognizedText: recognized, profile: profile)
    }

    /// Parses structured OCR output using `profile`.
    public static func parse(
        recognizedText: RecognizedText,
        profile: IDCardProfile = .generic
    ) throws -> IDCard {
        try profile.profile.parse(recognizedText: recognizedText)
    }

    /// Pure text entry point for parsing OCR text using `profile`.
    public static func parse(
        text: String,
        profile: IDCardProfile = .generic
    ) throws -> IDCard {
        let recognized = RecognizedText(plainText: text)
        return try profile.profile.parse(recognizedText: recognized)
    }
}
