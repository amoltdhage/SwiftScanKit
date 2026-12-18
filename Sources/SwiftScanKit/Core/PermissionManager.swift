import AVFoundation
import Photos

/// Authorization state for a system privacy resource.
public enum PermissionStatus: String, Sendable, Equatable, Hashable {
    /// The user has granted access.
    case authorized
    /// The user explicitly denied access.
    case denied
    /// Access is restricted by parental controls or device management.
    case restricted
    /// The system prompt has not been presented yet.
    case notDetermined

    /// Whether the resource can currently be used.
    public var isAuthorized: Bool {
        self == .authorized
    }
}

/// Centralized permission queries and requests for camera, microphone, and photo library access.
///
/// SwiftScanKit never requests permissions automatically on module import or view initialization;
/// permissions are queried or prompted only when a feature starts.
public enum PermissionManager {

    /// Returns the current authorization status for `resource` without prompting the user.
    public static func status(for resource: PermissionResource) -> PermissionStatus {
        switch resource {
        case .camera:
            return mapAVStatus(AVCaptureDevice.authorizationStatus(for: .video))
        case .microphone:
            return mapAVStatus(AVCaptureDevice.authorizationStatus(for: .audio))
        case .photos:
            return mapPhotoStatus(PHPhotoLibrary.authorizationStatus(for: .readWrite))
        }
    }

    /// Requests user authorization for `resource` if not yet determined, returning the resulting status.
    public static func request(_ resource: PermissionResource) async -> PermissionStatus {
        let current = status(for: resource)
        guard current == .notDetermined else {
            return current
        }

        switch resource {
        case .camera:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            return granted ? .authorized : status(for: .camera)
        case .microphone:
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            return granted ? .authorized : status(for: .microphone)
        case .photos:
            let phStatus = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            return mapPhotoStatus(phStatus)
        }
    }

    /// Ensures `resource` is authorized, prompting if `.notDetermined`, or throwing `.permissionDenied`.
    public static func ensureAuthorized(_ resource: PermissionResource) async throws {
        let resolved = await request(resource)
        guard resolved.isAuthorized else {
            throw SwiftScanError.permissionDenied(resource)
        }
    }

    private static func mapAVStatus(_ status: AVAuthorizationStatus) -> PermissionStatus {
        switch status {
        case .authorized: return .authorized
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .denied
        }
    }

    private static func mapPhotoStatus(_ status: PHAuthorizationStatus) -> PermissionStatus {
        switch status {
        case .authorized, .limited: return .authorized
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .denied
        }
    }
}
