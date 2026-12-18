import CoreGraphics
import Foundation

/// A detected barcode or 2D matrix code.
public struct Barcode: Sendable, Equatable, Hashable, Identifiable {
    public let id: UUID
    /// Decoded string payload when present.
    public let payloadString: String?
    /// Symbology format of the barcode.
    public let symbology: Symbology
    /// Normalized `[0, 1]` bounding box in top-left image/preview coordinates.
    public let bounds: CGRect
    /// Detection confidence in `[0, 1]`.
    public let confidence: Float

    public init(
        id: UUID = UUID(),
        payloadString: String?,
        symbology: Symbology,
        bounds: CGRect,
        confidence: Float = 1.0
    ) {
        self.id = id
        self.payloadString = payloadString
        self.symbology = symbology
        self.bounds = bounds
        self.confidence = confidence
    }
}
