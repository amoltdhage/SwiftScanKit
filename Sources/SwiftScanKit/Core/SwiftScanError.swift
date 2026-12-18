import Foundation

/// System resources that require explicit user authorization before use.
public enum PermissionResource: String, Sendable, Equatable, Hashable, CaseIterable {
    /// Device camera hardware.
    case camera
    /// Device microphone hardware.
    case microphone
    /// User's Photo Library.
    case photos

    /// Human-readable resource name for error descriptions.
    public var displayName: String {
        switch self {
        case .camera: return "Camera"
        case .microphone: return "Microphone"
        case .photos: return "Photo Library"
        }
    }
}

/// Typed errors thrown across all SwiftScanKit modules.
public enum SwiftScanError: Error, LocalizedError, Sendable, Equatable {
    /// Required system permission was denied or restricted by the user or device policy.
    case permissionDenied(PermissionResource)
    /// No suitable camera device is available or the capture session could not start.
    case cameraUnavailable(reason: String)
    /// Optical character recognition completed without detecting any readable text.
    case noTextFound
    /// Barcode detection completed without finding a matching symbology.
    case noBarcodeFound
    /// The input image lacked sufficient resolution, contrast, or data to process reliably.
    case lowQualityImage(reason: String)
    /// A structured parser could not extract required fields from the supplied input.
    case parsingFailed(feature: String, reason: String)
    /// The user dismissed or cancelled an interactive scanning session.
    case cancelled
    /// The requested capability is not supported on the current hardware or OS configuration.
    case unsupportedFeature(device: String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied(let resource):
            return "\(resource.displayName) access was denied. Enable permission in Settings to continue."
        case .cameraUnavailable(let reason):
            return "Camera is unavailable: \(reason)"
        case .noTextFound:
            return "No recognizable text was found in the image."
        case .noBarcodeFound:
            return "No matching barcode or QR code was detected."
        case .lowQualityImage(let reason):
            return "Image quality is too low for scanning: \(reason)"
        case .parsingFailed(let feature, let reason):
            return "\(feature) parsing failed: \(reason)"
        case .cancelled:
            return "Scanning was cancelled."
        case .unsupportedFeature(let device):
            return "This scanning feature is not supported on \(device)."
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .permissionDenied(let resource):
            return "Open Settings and grant \(resource.displayName) access for this app."
        case .cameraUnavailable:
            return "Verify the device has a working camera and is not running in a camera-restricted environment."
        case .noTextFound:
            return "Ensure the text is well-lit, in focus, and fills a reasonable portion of the frame."
        case .noBarcodeFound:
            return "Hold the barcode steady inside the scan frame with even lighting."
        case .lowQualityImage:
            return "Capture a sharper, brighter image with minimal glare or motion blur."
        case .parsingFailed:
            return "Check that the document or card matches a supported format and is clearly legible."
        case .cancelled:
            return nil
        case .unsupportedFeature:
            return "Use a physical iOS device with the required VisionKit or camera capabilities."
        }
    }
}
