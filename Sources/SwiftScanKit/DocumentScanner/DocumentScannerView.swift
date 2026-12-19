import SwiftUI
import UIKit
@preconcurrency import VisionKit

/// SwiftUI wrapper around Apple's `VNDocumentCameraViewController`.
///
/// Present inside a `.sheet` or `.fullScreenCover`:
/// ```swift
/// DocumentScannerView { result in
///     pages = (try? result.get()) ?? []
/// }
/// ```
@MainActor
public struct DocumentScannerView: View {
    private let config: DocumentScannerConfig
    private let onCompletion: (Result<[ScannedPage], SwiftScanError>) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var permissionError: SwiftScanError?
    @State private var isAuthorized = false

    public init(
        config: DocumentScannerConfig = DocumentScannerConfig(),
        onCompletion: @escaping (Result<[ScannedPage], SwiftScanError>) -> Void
    ) {
        self.config = config
        self.onCompletion = onCompletion
    }

    public init(
        maxPages: Int? = nil,
        quality: DocumentScanQuality = .full,
        autoRecognizeText: Bool = false,
        onCompletion: @escaping (Result<[ScannedPage], SwiftScanError>) -> Void
    ) {
        self.config = DocumentScannerConfig(
            maxPages: maxPages,
            quality: quality,
            autoRecognizeText: autoRecognizeText
        )
        self.onCompletion = onCompletion
    }

    public var body: some View {
        Group {
            if !VNDocumentCameraViewController.isSupported {
                unsupportedView
            } else if let permissionError {
                permissionDeniedView(permissionError)
            } else if isAuthorized {
                DocumentCameraRepresentable(config: config) { result in
                    onCompletion(result)
                    dismiss()
                }
                .ignoresSafeArea()
            } else {
                ProgressView {
                    Text("Preparing document scanner…", bundle: .module)
                }
                .accessibilityLabel("Preparing document scanner")
            }
        }
        .task {
            guard VNDocumentCameraViewController.isSupported else {
                return
            }
            do {
                try await PermissionManager.ensureAuthorized(.camera)
                isAuthorized = true
            } catch let error as SwiftScanError {
                permissionError = error
                onCompletion(.failure(error))
            } catch {
                let scanError = SwiftScanError.cameraUnavailable(reason: error.localizedDescription)
                permissionError = scanError
                onCompletion(.failure(scanError))
            }
        }
    }

    private var unsupportedView: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc.viewfinder")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("Document Scanner Unavailable", bundle: .module)
                .font(.headline)
            Text("VNDocumentCameraViewController requires a physical iOS device with a camera.", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                onCompletion(.failure(.unsupportedFeature(device: UIDevice.current.model)))
                dismiss()
            } label: {
                Text("Close", bundle: .module)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .accessibilityElement(children: .combine)
    }

    private func permissionDeniedView(_ error: SwiftScanError) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.fill")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("Camera Access Required", bundle: .module)
                .font(.headline)
            Text(error.localizedDescription)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text("Open Settings", bundle: .module)
                }
                .buttonStyle(.borderedProminent)
                Button {
                    dismiss()
                } label: {
                    Text("Cancel", bundle: .module)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding()
    }
}

@MainActor
private struct DocumentCameraRepresentable: UIViewControllerRepresentable {
    let config: DocumentScannerConfig
    let onFinish: (Result<[ScannedPage], SwiftScanError>) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(config: config, onFinish: onFinish)
    }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let config: DocumentScannerConfig
        let onFinish: (Result<[ScannedPage], SwiftScanError>) -> Void

        init(config: DocumentScannerConfig, onFinish: @escaping (Result<[ScannedPage], SwiftScanError>) -> Void) {
            self.config = config
            self.onFinish = onFinish
        }

        nonisolated func documentCameraViewController(
            _ controller: VNDocumentCameraViewController,
            didFinishWith scan: VNDocumentCameraScan
        ) {
            MainActor.assumeIsolated {
                let rawImages = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
                let config = self.config
                let onFinish = self.onFinish
                Task { @MainActor in
                    let pages = await DocumentScanner.buildScannedPages(from: rawImages, config: config)
                    onFinish(.success(pages))
                }
            }
        }

        nonisolated func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            MainActor.assumeIsolated {
                onFinish(.failure(.cancelled))
            }
        }

        nonisolated func documentCameraViewController(
            _ controller: VNDocumentCameraViewController,
            didFailWithError error: Error
        ) {
            MainActor.assumeIsolated {
                onFinish(.failure(.cameraUnavailable(reason: error.localizedDescription)))
            }
        }
    }
}
