import Foundation
import Vision

/// BCP-47 language specifier for text recognition.
public struct ScanLanguage: Sendable, Equatable, Hashable, ExpressibleByStringLiteral {
    /// BCP-47 language identifier (for example, `"en-US"` or `"hi-IN"`).
    public let identifier: String

    public init(_ identifier: String) {
        self.identifier = identifier
    }

    public init(stringLiteral value: StringLiteralType) {
        self.identifier = value
    }

    public static let english = ScanLanguage("en-US")
    public static let hindi = ScanLanguage("hi-IN")
    public static let spanish = ScanLanguage("es-ES")
    public static let french = ScanLanguage("fr-FR")
    public static let german = ScanLanguage("de-DE")
    public static let italian = ScanLanguage("it-IT")
    public static let portuguese = ScanLanguage("pt-BR")
    public static let chineseSimplified = ScanLanguage("zh-Hans")
    public static let chineseTraditional = ScanLanguage("zh-Hant")
    public static let japanese = ScanLanguage("ja-JP")
    public static let korean = ScanLanguage("ko-KR")
    public static let arabic = ScanLanguage("ar-SA")
}

/// Speed vs. accuracy trade-off for `TextRecognizer`.
public enum TextRecognitionLevel: Sendable, Equatable, Hashable {
    /// Maximum accuracy; recommended for still images, business cards, and IDs.
    case accurate
    /// Low-latency recognition suited for live camera streams.
    case fast

    var vnLevel: VNRequestTextRecognitionLevel {
        switch self {
        case .accurate: return .accurate
        case .fast: return .fast
        }
    }
}

/// Configuration for `TextRecognizer`.
public struct TextRecognizerConfig: Sendable, Equatable {
    /// Recognition accuracy level. Defaults to `.accurate`.
    public var recognitionLevel: TextRecognitionLevel
    /// Languages prioritized during recognition. Empty lets Vision auto-detect.
    public var languages: [ScanLanguage]
    /// Enables dictionary-based language correction during recognition.
    public var usesLanguageCorrection: Bool
    /// Automatically detects scripts/languages when supported by the OS.
    public var automaticallyDetectsLanguage: Bool
    /// Minimum normalized character height (`0...1`) considered for recognition.
    public var minimumTextHeight: Float

    public init(
        recognitionLevel: TextRecognitionLevel = .accurate,
        languages: [ScanLanguage] = [.english],
        usesLanguageCorrection: Bool = true,
        automaticallyDetectsLanguage: Bool = false,
        minimumTextHeight: Float = 0.0
    ) {
        self.recognitionLevel = recognitionLevel
        self.languages = languages
        self.usesLanguageCorrection = usesLanguageCorrection
        self.automaticallyDetectsLanguage = automaticallyDetectsLanguage
        self.minimumTextHeight = minimumTextHeight
    }
}
