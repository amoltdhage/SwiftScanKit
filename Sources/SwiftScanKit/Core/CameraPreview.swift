@preconcurrency import AVFoundation
import SwiftUI
import UIKit

/// Internal sendable box for transferring an `AVCaptureVideoPreviewLayer` reference to `CameraSession`.
struct PreviewLayerBox: @unchecked Sendable {
    let layer: AVCaptureVideoPreviewLayer
}

/// SwiftUI live camera preview backed by `AVCaptureVideoPreviewLayer`.
///
/// Automatically tracks interface orientation changes and resizes cleanly
/// inside any SwiftUI layout container.
@MainActor
public struct CameraPreview: UIViewRepresentable {
    private let cameraSession: CameraSession?
    private let rawSession: AVCaptureSession?
    /// Layer gravity mode. Defaults to `.resizeAspectFill`.
    public var videoGravity: AVLayerVideoGravity

    /// Creates a preview bound to a SwiftScanKit `CameraSession` actor.
    public init(
        session: CameraSession,
        videoGravity: AVLayerVideoGravity = .resizeAspectFill
    ) {
        self.cameraSession = session
        self.rawSession = nil
        self.videoGravity = videoGravity
    }

    /// Creates a preview directly from an `AVCaptureSession`.
    public init(
        captureSession: AVCaptureSession,
        videoGravity: AVLayerVideoGravity = .resizeAspectFill
    ) {
        self.cameraSession = nil
        self.rawSession = captureSession
        self.videoGravity = videoGravity
    }

    public func makeUIView(context: Context) -> PreviewContainerView {
        let view = PreviewContainerView()
        view.previewLayer.videoGravity = videoGravity
        attachSession(to: view.previewLayer)
        view.updateOrientation()
        return view
    }

    public func updateUIView(_ uiView: PreviewContainerView, context: Context) {
        uiView.previewLayer.videoGravity = videoGravity
        if let rawSession, uiView.previewLayer.session !== rawSession {
            uiView.previewLayer.session = rawSession
        }
        uiView.updateOrientation()
    }

    private func attachSession(to layer: AVCaptureVideoPreviewLayer) {
        if let rawSession {
            layer.session = rawSession
        } else if let cameraSession {
            let box = PreviewLayerBox(layer: layer)
            Task {
                await cameraSession.attachPreviewLayer(box)
            }
        }
    }
}

/// UIKit container whose backing layer is an `AVCaptureVideoPreviewLayer`.
public final class PreviewContainerView: UIView {
    public override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    /// The underlying `AVCaptureVideoPreviewLayer`.
    public var previewLayer: AVCaptureVideoPreviewLayer {
        // Safe force-cast guaranteed by `layerClass`.
        layer as! AVCaptureVideoPreviewLayer
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        updateOrientation()
    }

    func updateOrientation() {
        guard let connection = previewLayer.connection else { return }
        let orientation = OrientationCoordinator.currentOrientation()
        OrientationCoordinator.apply(orientation, to: connection)
    }
}
