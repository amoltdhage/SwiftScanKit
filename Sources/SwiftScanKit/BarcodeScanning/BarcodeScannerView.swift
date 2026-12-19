import SwiftUI
import UIKit

/// SwiftUI live barcode and QR code scanner view with scan reticle, torch control, and haptic feedback.
///
/// ```swift
/// BarcodeScannerView(symbologies: [.qr, .code128]) { code in
///     print("scanned: \(code.payloadString ?? "")")
/// }
/// ```
@MainActor
public struct BarcodeScannerView: View {
    private let config: BarcodeScannerConfig
    private let onDetected: (Barcode) -> Void

    @State private var session: CameraSession
    @State private var isTorchOn = false
    @State private var hasTorch = false
    @State private var errorState: SwiftScanError?
    @State private var highlightedBounds: CGRect?
    @State private var deduplicator: ScanDeduplicator

    public init(
        symbologies: [Symbology] = Symbology.common,
        onDetected: @escaping (Barcode) -> Void
    ) {
        let resolvedConfig = BarcodeScannerConfig(symbologies: symbologies)
        self.config = resolvedConfig
        self.onDetected = onDetected
        self._deduplicator = State(initialValue: ScanDeduplicator(interval: resolvedConfig.deduplicationInterval))
        self._session = State(initialValue: CameraSession(
            config: CameraSessionConfig(
                position: resolvedConfig.cameraPosition,
                preset: .high,
                emitsVideoFrames: false,
                metadataObjectTypes: resolvedConfig.symbologies.map(\.avMetadataObjectType)
            )
        ))
    }

    public init(
        config: BarcodeScannerConfig,
        onDetected: @escaping (Barcode) -> Void
    ) {
        self.config = config
        self.onDetected = onDetected
        self._deduplicator = State(initialValue: ScanDeduplicator(interval: config.deduplicationInterval))
        self._session = State(initialValue: CameraSession(
            config: CameraSessionConfig(
                position: config.cameraPosition,
                preset: .high,
                emitsVideoFrames: false,
                metadataObjectTypes: config.symbologies.map(\.avMetadataObjectType)
            )
        ))
    }

    public var body: some View {
        ZStack {
            if let errorState {
                errorFallbackView(errorState)
            } else {
                CameraPreview(session: session)
                    .ignoresSafeArea()
                    .accessibilityLabel("Live barcode scanner camera preview")

                if config.showsScanOverlay {
                    reticleOverlay
                }

                if let bounds = highlightedBounds {
                    detectionHighlight(bounds)
                }

                controlsOverlay
            }
        }
        .background(Color.black)
        .task {
            await startScanning()
        }
        .onDisappear {
            Task {
                _ = try? await session.setTorch(false)
                await session.stop()
            }
        }
    }

    private var reticleOverlay: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height) * 0.68
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.85), lineWidth: 2.5)
                .frame(width: side, height: side * 0.72)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                .shadow(color: .black.opacity(0.35), radius: 6)
                .accessibilityHidden(true)
        }
    }

    private func detectionHighlight(_ normalizedBounds: CGRect) -> some View {
        GeometryReader { proxy in
            let rect = Geometry.denormalize(normalizedBounds, in: proxy.size)
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.green, lineWidth: 3)
                .frame(width: max(rect.width, 20), height: max(rect.height, 20))
                .position(x: rect.midX, y: rect.midY)
                .animation(.easeOut(duration: 0.15), value: rect)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var controlsOverlay: some View {
        VStack {
            HStack {
                Spacer()
                if config.showsTorchButton && hasTorch {
                    Button {
                        toggleTorch()
                    } label: {
                        Image(systemName: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(isTorchOn ? .yellow : .white)
                            .padding(12)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel(isTorchOn ? "Turn off flashlight" : "Turn on flashlight")
                    .accessibilityHint("Toggles the camera torch to illuminate barcodes")
                }
            }
            .padding()

            Spacer()

            Text("Align barcode within frame", bundle: .module)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 28)
                .accessibilityLabel(Text("Align barcode within frame", bundle: .module))
        }
    }

    private func errorFallbackView(_ error: SwiftScanError) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "qrcode.viewfinder")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("Barcode Scanner Unavailable", bundle: .module)
                .font(.headline)
                .foregroundStyle(.primary)
            Text(error.localizedDescription)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if case .permissionDenied = error {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text("Open Settings", bundle: .module)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }

    private func startScanning() async {
        do {
            try await session.start()
            hasTorch = await session.hasTorch
            let stream = await BarcodeScanner.stream(session: session, types: config.symbologies)

            for await batch in stream {
                if Task.isCancelled { break }
                for code in batch {
                    handleDetection(code)
                }
            }
        } catch let scanError as SwiftScanError {
            errorState = scanError
        } catch {
            errorState = .cameraUnavailable(reason: error.localizedDescription)
        }
    }

    private func handleDetection(_ code: Barcode) {
        let dedupKey = "\(code.symbology.rawValue):\(code.payloadString ?? "")"
        guard deduplicator.shouldEmit(key: dedupKey) else {
            return
        }
        highlightedBounds = code.bounds

        if config.enablesHaptics {
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
        }
        onDetected(code)
    }

    private func toggleTorch() {
        let target = !isTorchOn
        Task {
            if let active = try? await session.setTorch(target) {
                isTorchOn = active ? target : false
            }
        }
    }
}
