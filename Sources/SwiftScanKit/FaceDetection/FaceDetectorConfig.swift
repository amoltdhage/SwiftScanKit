import Foundation

/// Configuration for `FaceDetector`.
public struct FaceDetectorConfig: Sendable, Equatable {
    /// Detects detailed 76-point facial landmarks (eyes, eyebrows, nose, lips, contour, pupils).
    public var detectLandmarks: Bool
    /// Computes Apple's face capture quality score (`0...1`), useful for selfie/ID gating.
    public var evaluateCaptureQuality: Bool

    public init(
        detectLandmarks: Bool = true,
        evaluateCaptureQuality: Bool = false
    ) {
        self.detectLandmarks = detectLandmarks
        self.evaluateCaptureQuality = evaluateCaptureQuality
    }
}
