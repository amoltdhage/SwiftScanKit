@preconcurrency import AVFoundation
import CoreMedia
import ImageIO
import UIKit

/// Camera lens position.
public enum CameraPosition: Sendable, Equatable, Hashable {
    /// Rear-facing primary camera.
    case back
    /// Front-facing TrueDepth / FaceTime camera.
    case front

    var avPosition: AVCaptureDevice.Position {
        switch self {
        case .back: return .back
        case .front: return .front
        }
    }
}

/// Configuration for `CameraSession`.
public struct CameraSessionConfig: Sendable, Equatable {
    /// Desired camera position. Defaults to `.back`.
    public var position: CameraPosition
    /// Capture quality preset. Defaults to `.high`.
    public var preset: AVCaptureSession.Preset
    /// Whether raw video sample buffers should be emitted via `frames()`.
    public var emitsVideoFrames: Bool
    /// Machine-readable metadata types to emit via `metadataStream()` (e.g., QR/barcodes).
    public var metadataObjectTypes: [AVMetadataObject.ObjectType]
    /// Maximum frames per second to forward to consumers (`nil` uses the camera's native rate).
    public var maxFrameRate: Double?

    public init(
        position: CameraPosition = .back,
        preset: AVCaptureSession.Preset = .high,
        emitsVideoFrames: Bool = true,
        metadataObjectTypes: [AVMetadataObject.ObjectType] = [],
        maxFrameRate: Double? = nil
    ) {
        self.position = position
        self.preset = preset
        self.emitsVideoFrames = emitsVideoFrames
        self.metadataObjectTypes = metadataObjectTypes
        self.maxFrameRate = maxFrameRate
    }
}

/// A lightweight Sendable representation of an `AVMetadataMachineReadableCodeObject`.
public struct RawMetadataDetection: Sendable, Equatable {
    /// Decoded string payload if available.
    public let stringValue: String?
    /// Raw AVFoundation symbology identifier.
    public let type: AVMetadataObject.ObjectType
    /// Normalized bounding box (`[0, 1]`, top-left origin in preview metadata space).
    public let bounds: CGRect

    public init(stringValue: String?, type: AVMetadataObject.ObjectType, bounds: CGRect) {
        self.stringValue = stringValue
        self.type = type
        self.bounds = bounds
    }
}

/// Thread-safe actor owning an `AVCaptureSession` for camera preview, video frames, and metadata scanning.
///
/// All session configuration, device selection, torch control, and start/stop lifecycle
/// execute isolated inside this actor so consumers never juggle capture queues directly.
public actor CameraSession {
    private let captureSession = AVCaptureSession()

    private var config: CameraSessionConfig
    private var currentDevice: AVCaptureDevice?
    private var videoInput: AVCaptureDeviceInput?
    private var videoOutput: AVCaptureVideoDataOutput?
    private var metadataOutput: AVCaptureMetadataOutput?
    private var isConfigured = false
    private var currentOrientation: ScanOrientation = .portrait

    private let sampleQueue = DispatchQueue(label: "com.swiftscankit.camera.samples", qos: .userInitiated)
    private let metadataQueue = DispatchQueue(label: "com.swiftscankit.camera.metadata", qos: .userInitiated)
    private let delegateProxy = CaptureDelegateProxy()

    /// Creates a `CameraSession` with the given configuration.
    public init(config: CameraSessionConfig = CameraSessionConfig()) {
        self.config = config
    }

    /// Attaches an `AVCaptureVideoPreviewLayer` to this session's internal `AVCaptureSession`.
    func attachPreviewLayer(_ box: PreviewLayerBox) {
        let session = captureSession
        DispatchQueue.main.async {
            box.layer.session = session
        }
    }

    /// Configures and starts the capture session after verifying camera permission.
    public func start() async throws {
        try await PermissionManager.ensureAuthorized(.camera)

        let orientation = await OrientationCoordinator.currentOrientation()
        currentOrientation = orientation
        delegateProxy.updateOrientation(orientation, isFrontCamera: config.position == .front)

        if !isConfigured {
            try configureSession()
        }

        if !captureSession.isRunning {
            captureSession.startRunning()
        }
    }

    /// Stops the capture session if currently running.
    public func stop() {
        if captureSession.isRunning {
            captureSession.stopRunning()
        }
        delegateProxy.finishAll()
    }

    /// Updates the session orientation so preview connections and frame metadata stay aligned.
    public func updateOrientation(_ orientation: ScanOrientation) {
        currentOrientation = orientation
        delegateProxy.updateOrientation(orientation, isFrontCamera: config.position == .front)

        if let videoOutput, let connection = videoOutput.connection(with: .video) {
            OrientationCoordinator.apply(orientation, to: connection)
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = (config.position == .front)
            }
        }
    }

    /// Toggles the device torch on or off if the active camera supports a torch.
    @discardableResult
    public func setTorch(_ enabled: Bool) throws -> Bool {
        guard let device = currentDevice, device.hasTorch else {
            return false
        }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if enabled {
                try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
            } else {
                device.torchMode = .off
            }
            return device.isTorchActive || !enabled
        } catch {
            throw SwiftScanError.cameraUnavailable(reason: error.localizedDescription)
        }
    }

    /// Returns whether the active camera device has a controllable torch.
    public var hasTorch: Bool {
        currentDevice?.hasTorch ?? false
    }

    /// Switches between front and rear cameras while preserving outputs.
    public func switchCamera(to position: CameraPosition? = nil) throws {
        let nextPosition = position ?? (config.position == .back ? .front : .back)
        config.position = nextPosition
        delegateProxy.updateOrientation(currentOrientation, isFrontCamera: nextPosition == .front)

        if isConfigured {
            try configureSession()
        }
    }

    /// Updates active metadata object types on the fly without tearing down the session.
    public func setMetadataObjectTypes(_ types: [AVMetadataObject.ObjectType]) {
        config.metadataObjectTypes = types
        guard let metadataOutput else { return }
        let supported = types.filter { metadataOutput.availableMetadataObjectTypes.contains($0) }
        metadataOutput.metadataObjectTypes = supported
    }

    /// Returns an `AsyncStream` of live video frames while the session is running.
    public func frames() -> AsyncStream<CameraFrame> {
        delegateProxy.updateMaxFrameRate(config.maxFrameRate)
        return delegateProxy.makeFrameStream()
    }

    /// Returns an `AsyncStream` of metadata object batches detected by `AVCaptureMetadataOutput`.
    public func metadataDetections() -> AsyncStream<[RawMetadataDetection]> {
        delegateProxy.makeMetadataStream()
    }

    // MARK: - Session Configuration

    private func configureSession() throws {
        guard let device = resolveCameraDevice(for: config.position) else {
            throw SwiftScanError.cameraUnavailable(
                reason: "No \(config.position == .back ? "rear" : "front") video capture device found."
            )
        }

        captureSession.beginConfiguration()
        defer { captureSession.commitConfiguration() }

        if captureSession.canSetSessionPreset(config.preset) {
            captureSession.sessionPreset = config.preset
        }

        if let existingInput = videoInput {
            captureSession.removeInput(existingInput)
            videoInput = nil
        }

        let input: AVCaptureDeviceInput
        do {
            input = try AVCaptureDeviceInput(device: device)
        } catch {
            throw SwiftScanError.cameraUnavailable(reason: error.localizedDescription)
        }

        guard captureSession.canAddInput(input) else {
            throw SwiftScanError.cameraUnavailable(reason: "Unable to attach camera input to capture session.")
        }
        captureSession.addInput(input)
        videoInput = input
        currentDevice = device

        if config.emitsVideoFrames {
            if videoOutput == nil {
                let output = AVCaptureVideoDataOutput()
                output.alwaysDiscardsLateVideoFrames = true
                output.videoSettings = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
                ]
                output.setSampleBufferDelegate(delegateProxy, queue: sampleQueue)
                if captureSession.canAddOutput(output) {
                    captureSession.addOutput(output)
                    videoOutput = output
                }
            }
            if let videoOutput, let connection = videoOutput.connection(with: .video) {
                OrientationCoordinator.apply(currentOrientation, to: connection)
                if connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring = false
                    connection.isVideoMirrored = (config.position == .front)
                }
            }
        }

        if !config.metadataObjectTypes.isEmpty || metadataOutput != nil {
            if metadataOutput == nil {
                let output = AVCaptureMetadataOutput()
                output.setMetadataObjectsDelegate(delegateProxy, queue: metadataQueue)
                if captureSession.canAddOutput(output) {
                    captureSession.addOutput(output)
                    metadataOutput = output
                }
            }
            if let metadataOutput {
                let supported = config.metadataObjectTypes.filter {
                    metadataOutput.availableMetadataObjectTypes.contains($0)
                }
                metadataOutput.metadataObjectTypes = supported
            }
        }

        configureAutoFocus(on: device)
        isConfigured = true
    }

    private func resolveCameraDevice(for position: CameraPosition) -> AVCaptureDevice? {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera],
            mediaType: .video,
            position: position.avPosition
        )
        return discovery.devices.first ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position.avPosition)
    }

    private func configureAutoFocus(on device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
        } catch {
            // Non-fatal: camera continues with default focus/exposure settings.
        }
    }
}

// MARK: - Capture Delegate Proxy

private final class CaptureDelegateProxy: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureMetadataOutputObjectsDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var frameContinuations: [UUID: AsyncStream<CameraFrame>.Continuation] = [:]
    private var metadataContinuations: [UUID: AsyncStream<[RawMetadataDetection]>.Continuation] = [:]
    private var orientation: ScanOrientation = .portrait
    private var isFrontCamera = false
    private var minFrameInterval: TimeInterval = 0
    private var lastEmittedTime: TimeInterval = 0

    func updateOrientation(_ orientation: ScanOrientation, isFrontCamera: Bool) {
        lock.lock()
        self.orientation = orientation
        self.isFrontCamera = isFrontCamera
        lock.unlock()
    }

    func updateMaxFrameRate(_ fps: Double?) {
        lock.lock()
        if let fps, fps > 0 {
            minFrameInterval = 1.0 / fps
        } else {
            minFrameInterval = 0
        }
        lock.unlock()
    }

    func makeFrameStream() -> AsyncStream<CameraFrame> {
        let id = UUID()
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            lock.lock()
            frameContinuations[id] = continuation
            lock.unlock()

            continuation.onTermination = { [weak self] _ in
                self?.removeFrameContinuation(id: id)
            }
        }
    }

    func makeMetadataStream() -> AsyncStream<[RawMetadataDetection]> {
        let id = UUID()
        return AsyncStream(bufferingPolicy: .bufferingNewest(2)) { continuation in
            lock.lock()
            metadataContinuations[id] = continuation
            lock.unlock()

            continuation.onTermination = { [weak self] _ in
                self?.removeMetadataContinuation(id: id)
            }
        }
    }

    func finishAll() {
        lock.lock()
        let frames = Array(frameContinuations.values)
        let metadata = Array(metadataContinuations.values)
        frameContinuations.removeAll()
        metadataContinuations.removeAll()
        lock.unlock()

        frames.forEach { $0.finish() }
        metadata.forEach { $0.finish() }
    }

    private func removeFrameContinuation(id: UUID) {
        lock.lock()
        frameContinuations.removeValue(forKey: id)
        lock.unlock()
    }

    private func removeMetadataContinuation(id: UUID) {
        lock.lock()
        metadataContinuations.removeValue(forKey: id)
        lock.unlock()
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        lock.lock()
        let activeContinuations = Array(frameContinuations.values)
        let minInterval = minFrameInterval
        let previousTime = lastEmittedTime
        let now = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        if minInterval > 0, now.isFinite, (now - previousTime) < minInterval {
            lock.unlock()
            return
        }
        if now.isFinite {
            lastEmittedTime = now
        }
        // When videoConnection orientation is already applied, sampleBuffer is upright (.up) unless mirrored.
        let frameOrientation: CGImagePropertyOrientation = isFrontCamera ? .upMirrored : .up
        lock.unlock()

        guard !activeContinuations.isEmpty,
              let frame = CameraFrame(sampleBuffer: sampleBuffer, orientation: frameOrientation) else {
            return
        }

        for continuation in activeContinuations {
            continuation.yield(frame)
        }
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        lock.lock()
        let activeContinuations = Array(metadataContinuations.values)
        lock.unlock()

        guard !activeContinuations.isEmpty else { return }

        let detections: [RawMetadataDetection] = metadataObjects.compactMap { object in
            guard let readable = object as? AVMetadataMachineReadableCodeObject else { return nil }
            return RawMetadataDetection(
                stringValue: readable.stringValue,
                type: readable.type,
                bounds: Geometry.clampedNormalized(readable.bounds)
            )
        }

        guard !detections.isEmpty else { return }
        for continuation in activeContinuations {
            continuation.yield(detections)
        }
    }
}
