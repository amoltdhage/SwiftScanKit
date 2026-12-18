import CoreGraphics
import ImageIO
import UIKit

/// Content scaling modes used when projecting normalized coordinates into view frames.
public enum ImageContentMode: Sendable, Equatable {
    /// Scales proportionally to fit entirely inside the container (letterboxed).
    case aspectFit
    /// Scales proportionally to fill the entire container (cropped edges).
    case aspectFill
}

/// Deterministic coordinate-space and orientation conversion helpers.
///
/// Apple's Vision framework reports normalized `[0, 1]` coordinates using a
/// **bottom-left** origin, whereas UIKit and SwiftUI use a **top-left** origin.
/// SwiftScanKit converts every public bounding box and point to top-left
/// normalized coordinates before returning results.
public enum Geometry {

    // MARK: - Vision <-> UIKit Normalized Conversions

    /// Converts a Vision normalized rect (bottom-left origin) into UIKit/SwiftUI normalized space (top-left origin).
    public static func visionRectToUIKit(_ rect: CGRect) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: 1.0 - rect.origin.y - rect.size.height,
            width: rect.size.width,
            height: rect.size.height
        )
    }

    /// Converts a UIKit/SwiftUI normalized rect (top-left origin) into Vision normalized space (bottom-left origin).
    public static func uikitRectToVision(_ rect: CGRect) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: 1.0 - rect.origin.y - rect.size.height,
            width: rect.size.width,
            height: rect.size.height
        )
    }

    /// Converts a Vision normalized point (bottom-left origin) into UIKit/SwiftUI normalized space (top-left origin).
    public static func visionPointToUIKit(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: 1.0 - point.y)
    }

    /// Converts a UIKit/SwiftUI normalized point (top-left origin) into Vision normalized space (bottom-left origin).
    public static func uikitPointToVision(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: 1.0 - point.y)
    }

    // MARK: - Clamping

    /// Clamps a normalized point so `x` and `y` remain within `[0, 1]`.
    public static func clampedNormalized(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: min(max(point.x, 0), 1),
            y: min(max(point.y, 0), 1)
        )
    }

    /// Clamps a normalized rect so it stays within the unit square `[0, 1] x [0, 1]`.
    public static func clampedNormalized(_ rect: CGRect) -> CGRect {
        let minX = min(max(rect.minX, 0), 1)
        let minY = min(max(rect.minY, 0), 1)
        let maxX = min(max(rect.maxX, minX), 1)
        let maxY = min(max(rect.maxY, minY), 1)
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    // MARK: - Pixel / View Scaling

    /// Scales a top-left normalized rect `[0, 1]` to pixel or point coordinates inside `size`.
    public static func denormalize(_ normalizedRect: CGRect, in size: CGSize) -> CGRect {
        CGRect(
            x: normalizedRect.origin.x * size.width,
            y: normalizedRect.origin.y * size.height,
            width: normalizedRect.size.width * size.width,
            height: normalizedRect.size.height * size.height
        )
    }

    /// Scales a top-left normalized point `[0, 1]` to pixel or point coordinates inside `size`.
    public static func denormalize(_ normalizedPoint: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(
            x: normalizedPoint.x * size.width,
            y: normalizedPoint.y * size.height
        )
    }

    /// Normalizes a point-space rect inside `size` to `[0, 1]` top-left coordinates.
    public static func normalize(_ rect: CGRect, in size: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }
        return CGRect(
            x: rect.origin.x / size.width,
            y: rect.origin.y / size.height,
            width: rect.size.width / size.width,
            height: rect.size.height / size.height
        )
    }

    // MARK: - Aspect Fit / Fill Projection

    /// Computes the rendered frame of an image inside a container using `contentMode`.
    public static func renderedFrame(
        for imageSize: CGSize,
        in containerSize: CGSize,
        contentMode: ImageContentMode = .aspectFit
    ) -> CGRect {
        guard imageSize.width > 0,
              imageSize.height > 0,
              containerSize.width > 0,
              containerSize.height > 0 else {
            return .zero
        }

        let widthRatio = containerSize.width / imageSize.width
        let heightRatio = containerSize.height / imageSize.height
        let scale: CGFloat = switch contentMode {
        case .aspectFit: min(widthRatio, heightRatio)
        case .aspectFill: max(widthRatio, heightRatio)
        }

        let renderedWidth = imageSize.width * scale
        let renderedHeight = imageSize.height * scale
        let originX = (containerSize.width - renderedWidth) * 0.5
        let originY = (containerSize.height - renderedHeight) * 0.5
        return CGRect(x: originX, y: originY, width: renderedWidth, height: renderedHeight)
    }

    /// Projects a top-left normalized rect from image space into a SwiftUI/UIKit view container.
    public static func projectNormalizedRect(
        _ normalizedRect: CGRect,
        imageSize: CGSize,
        in containerSize: CGSize,
        contentMode: ImageContentMode = .aspectFit
    ) -> CGRect {
        let frame = renderedFrame(for: imageSize, in: containerSize, contentMode: contentMode)
        guard frame != .zero else { return .zero }
        return CGRect(
            x: frame.minX + normalizedRect.origin.x * frame.width,
            y: frame.minY + normalizedRect.origin.y * frame.height,
            width: normalizedRect.size.width * frame.width,
            height: normalizedRect.size.height * frame.height
        )
    }

    /// Projects a top-left normalized point from image space into a SwiftUI/UIKit view container.
    public static func projectNormalizedPoint(
        _ normalizedPoint: CGPoint,
        imageSize: CGSize,
        in containerSize: CGSize,
        contentMode: ImageContentMode = .aspectFit
    ) -> CGPoint {
        let frame = renderedFrame(for: imageSize, in: containerSize, contentMode: contentMode)
        guard frame != .zero else { return .zero }
        return CGPoint(
            x: frame.minX + normalizedPoint.x * frame.width,
            y: frame.minY + normalizedPoint.y * frame.height
        )
    }

    // MARK: - Orientation Mapping

    /// Maps a `UIImage.Orientation` to the corresponding `CGImagePropertyOrientation` expected by Vision.
    public static func cgImageOrientation(from uiOrientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch uiOrientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
