import UIKit

/// A single page captured by `DocumentScanner` or `DocumentScannerView`.
public struct ScannedPage: @unchecked Sendable, Identifiable, Equatable {
    /// Zero-based index of the page inside the scanning session.
    public let index: Int
    /// Full-resolution image returned by VisionKit.
    public let image: UIImage
    /// Perspective-corrected cropped image when available.
    public let croppedImage: UIImage?
    /// Recognized text from automatic OCR when `autoRecognizeText` is enabled.
    public let text: String?

    public var id: Int { index }

    public init(
        index: Int,
        image: UIImage,
        croppedImage: UIImage? = nil,
        text: String? = nil
    ) {
        self.index = index
        self.image = image
        self.croppedImage = croppedImage
        self.text = text
    }

    public static func == (lhs: ScannedPage, rhs: ScannedPage) -> Bool {
        lhs.index == rhs.index &&
        lhs.text == rhs.text &&
        lhs.image === rhs.image &&
        lhs.croppedImage === rhs.croppedImage
    }
}
