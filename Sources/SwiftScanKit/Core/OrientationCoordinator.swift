import AVFoundation
import CoreGraphics
import ImageIO
import UIKit

/// Logical display orientations handled across camera preview and Vision frame pipelines.
public enum ScanOrientation: Int, Sendable, Equatable, CaseIterable {
    case portrait = 0
    case portraitUpsideDown = 1
    case landscapeLeft = 2
    case landscapeRight = 3

    /// Initializes from a `UIInterfaceOrientation`.
    public init(interfaceOrientation: UIInterfaceOrientation) {
        switch interfaceOrientation {
        case .portrait: self = .portrait
        case .portraitUpsideDown: self = .portraitUpsideDown
        case .landscapeLeft: self = .landscapeLeft
        case .landscapeRight: self = .landscapeRight
        default: self = .portrait
        }
    }

    /// Initializes from a `UIDeviceOrientation`, falling back to `.portrait` for flat/unknown states.
    public init(deviceOrientation: UIDeviceOrientation) {
        switch deviceOrientation {
        case .portrait: self = .portrait
        case .portraitUpsideDown: self = .portraitUpsideDown
        case .landscapeLeft: self = .landscapeRight // Device home-button right => interface landscapeLeft/Right relation
        case .landscapeRight: self = .landscapeLeft
        default: self = .portrait
        }
    }

    /// Corresponding `AVCaptureVideoOrientation` for iOS 16+ connection alignment.
    public var avCaptureVideoOrientation: AVCaptureVideoOrientation {
        switch self {
        case .portrait: return .portrait
        case .portraitUpsideDown: return .portraitUpsideDown
        case .landscapeLeft: return .landscapeLeft
        case .landscapeRight: return .landscapeRight
        }
    }

    /// Video rotation angle in degrees (`0`, `90`, `180`, `270`).
    public var rotationAngleDegrees: CGFloat {
        switch self {
        case .portrait: return 90
        case .portraitUpsideDown: return 270
        case .landscapeLeft: return 180
        case .landscapeRight: return 0
        }
    }

    /// Corresponding `CGImagePropertyOrientation` for raw back-camera landscape-right sensor buffers.
    public func cgImagePropertyOrientation(isFrontCamera: Bool) -> CGImagePropertyOrientation {
        switch self {
        case .portrait:
            return isFrontCamera ? .leftMirrored : .right
        case .portraitUpsideDown:
            return isFrontCamera ? .rightMirrored : .left
        case .landscapeLeft:
            return isFrontCamera ? .downMirrored : .down
        case .landscapeRight:
            return isFrontCamera ? .upMirrored : .up
        }
    }
}

/// Coordinates orientation state between `UIWindowScene`, `AVCaptureConnection`, and Vision coordinate spaces.
public enum OrientationCoordinator {

    /// Returns the current interface orientation on the main actor.
    @MainActor
    public static func currentOrientation() -> ScanOrientation {
        let interfaceOrientation = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?
            .interfaceOrientation
            ?? UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first?
                .interfaceOrientation
            ?? .portrait
        return ScanOrientation(interfaceOrientation: interfaceOrientation)
    }

    /// Applies the requested orientation to an `AVCaptureConnection` when supported.
    public static func apply(_ orientation: ScanOrientation, to connection: AVCaptureConnection) {
        if #available(iOS 17.0, *) {
            let angle = orientation.rotationAngleDegrees
            if connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
        } else {
            let avOrientation = orientation.avCaptureVideoOrientation
            if connection.isVideoOrientationSupported {
                connection.videoOrientation = avOrientation
            }
        }
    }

    /// Transforms a normalized `[0, 1]` top-left rect from raw sensor orientation into display orientation.
    ///
    /// Useful when processing unrotated camera buffers or aligning overlay boxes across all 4 orientations.
    public static func rotateNormalizedRect(
        _ rect: CGRect,
        for orientation: ScanOrientation,
        mirrored: Bool = false
    ) -> CGRect {
        var transformed: CGRect
        switch orientation {
        case .portrait:
            // Raw landscape sensor rotated 90 deg CW for portrait
            transformed = CGRect(
                x: 1.0 - rect.maxY,
                y: rect.minX,
                width: rect.height,
                height: rect.width
            )
        case .portraitUpsideDown:
            // Raw landscape sensor rotated 90 deg CCW
            transformed = CGRect(
                x: rect.minY,
                y: 1.0 - rect.maxX,
                width: rect.height,
                height: rect.width
            )
        case .landscapeRight:
            transformed = rect
        case .landscapeLeft:
            transformed = CGRect(
                x: 1.0 - rect.maxX,
                y: 1.0 - rect.maxY,
                width: rect.width,
                height: rect.height
            )
        }

        if mirrored {
            transformed = CGRect(
                x: 1.0 - transformed.maxX,
                y: transformed.minY,
                width: transformed.width,
                height: transformed.height
            )
        }

        return Geometry.clampedNormalized(transformed)
    }
}
