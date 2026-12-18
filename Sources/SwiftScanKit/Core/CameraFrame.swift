@preconcurrency import CoreImage
import CoreMedia
import CoreVideo
import ImageIO
import UIKit

/// A single video frame emitted by `CameraSession`.
///
/// Wraps the underlying `CVPixelBuffer` along with frame dimensions, timestamp,
/// and Vision-ready orientation metadata.
public struct CameraFrame: @unchecked Sendable {
    /// Underlying pixel buffer for Vision or CoreImage processing.
    public let pixelBuffer: CVPixelBuffer
    /// Pixel width of the buffer.
    public let width: Int
    /// Pixel height of the buffer.
    public let height: Int
    /// Presentation timestamp of the captured frame.
    public let timestamp: CMTime
    /// Image orientation derived from the active camera position and interface orientation.
    public let orientation: CGImagePropertyOrientation

    private static let sharedCIContext = CIContext(options: [.useSoftwareRenderer: false])

    /// Creates a `CameraFrame` from a pixel buffer and metadata.
    public init(
        pixelBuffer: CVPixelBuffer,
        timestamp: CMTime,
        orientation: CGImagePropertyOrientation
    ) {
        self.pixelBuffer = pixelBuffer
        self.width = CVPixelBufferGetWidth(pixelBuffer)
        self.height = CVPixelBufferGetHeight(pixelBuffer)
        self.timestamp = timestamp
        self.orientation = orientation
    }

    /// Initializes a `CameraFrame` from a `CMSampleBuffer` if it contains an image buffer.
    public init?(sampleBuffer: CMSampleBuffer, orientation: CGImagePropertyOrientation) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return nil
        }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        self.init(pixelBuffer: buffer, timestamp: pts, orientation: orientation)
    }

    /// Renders this frame into an upright `CGImage`.
    public func cgImage() -> CGImage? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer).oriented(orientation)
        return Self.sharedCIContext.createCGImage(ciImage, from: ciImage.extent)
    }

    /// Renders this frame into an upright `UIImage`.
    public func uiImage() -> UIImage? {
        guard let cgImage = cgImage() else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
