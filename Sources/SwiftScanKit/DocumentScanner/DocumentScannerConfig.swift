import Foundation

/// Output image quality level for scanned document pages.
public enum DocumentScanQuality: Sendable, Equatable, Hashable {
    /// Balances memory and storage by downscaling very large captures to a 2048 px long edge.
    case medium
    /// Preserves the full-resolution image returned by VisionKit.
    case full
}

/// Configuration for `DocumentScanner` and `DocumentScannerView`.
public struct DocumentScannerConfig: Sendable, Equatable {
    /// Maximum number of pages accepted in a single session (`nil` allows unlimited pages).
    public var maxPages: Int?
    /// Image resolution handling for captured pages.
    public var quality: DocumentScanQuality
    /// Automatically runs `TextRecognizer` on each captured page when `true`.
    public var autoRecognizeText: Bool
    /// Languages used when `autoRecognizeText` is `true`.
    public var recognitionLanguages: [ScanLanguage]

    public init(
        maxPages: Int? = nil,
        quality: DocumentScanQuality = .full,
        autoRecognizeText: Bool = false,
        recognitionLanguages: [ScanLanguage] = [.english]
    ) {
        self.maxPages = maxPages
        self.quality = quality
        self.autoRecognizeText = autoRecognizeText
        self.recognitionLanguages = recognitionLanguages
    }
}
