import UIKit
@preconcurrency import VisionKit

/// Async entry point for presenting Apple's VisionKit document scanner (`VNDocumentCameraViewController`).
public enum DocumentScanner {

    /// Presents the system document scanner modally and returns the captured pages.
    ///
    /// - Parameters:
    ///   - maxPages: Optional upper bound on returned pages (`nil` keeps all scanned pages).
    ///   - quality: Resolution policy (`.full` or `.medium`).
    ///   - autoRecognizeText: Runs OCR on every page before returning when `true`.
    public static func scan(
        maxPages: Int? = nil,
        quality: DocumentScanQuality = .full,
        autoRecognizeText: Bool = false
    ) async throws -> [ScannedPage] {
        let config = DocumentScannerConfig(
            maxPages: maxPages,
            quality: quality,
            autoRecognizeText: autoRecognizeText
        )
        return try await scan(config: config)
    }

    /// Presents the system document scanner modally using a `DocumentScannerConfig`.
    @MainActor
    public static func scan(config: DocumentScannerConfig) async throws -> [ScannedPage] {
        guard VNDocumentCameraViewController.isSupported else {
            throw SwiftScanError.unsupportedFeature(device: UIDevice.current.model)
        }

        try await PermissionManager.ensureAuthorized(.camera)

        guard let presenter = topViewController() else {
            throw SwiftScanError.cameraUnavailable(reason: "No active window scene found to present the document scanner.")
        }

        let rawImages: [UIImage] = try await withCheckedThrowingContinuation { continuation in
            let coordinator = DocumentScanModalCoordinator(continuation: continuation, presenter: presenter)
            let controller = VNDocumentCameraViewController()
            controller.delegate = coordinator
            objc_setAssociatedObject(controller, &DocumentScanModalCoordinator.associatedKey, coordinator, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            presenter.present(controller, animated: true)
        }

        return await buildScannedPages(from: rawImages, config: config)
    }

    /// Converts raw `VNDocumentCameraScan` images into `[ScannedPage]` applying quality and auto-OCR options.
    static func buildScannedPages(
        from images: [UIImage],
        config: DocumentScannerConfig
    ) async -> [ScannedPage] {
        let limited: ArraySlice<UIImage> = if let maxPages = config.maxPages, maxPages > 0 {
            images.prefix(maxPages)
        } else {
            images[...]
        }

        var pages: [ScannedPage] = []
        pages.reserveCapacity(limited.count)

        for (index, original) in limited.enumerated() {
            let processedImage = applyQuality(config.quality, to: original)
            let recognizedText: String?
            if config.autoRecognizeText {
                recognizedText = (try? await TextRecognizer.recognize(
                    in: processedImage,
                    languages: config.recognitionLanguages
                ))?.text
            } else {
                recognizedText = nil
            }
            pages.append(ScannedPage(
                index: index,
                image: original,
                croppedImage: processedImage,
                text: recognizedText
            ))
        }
        return pages
    }

    private static func applyQuality(_ quality: DocumentScanQuality, to image: UIImage) -> UIImage {
        switch quality {
        case .full:
            return image
        case .medium:
            let maxDimension: CGFloat = 2048
            let longest = max(image.size.width, image.size.height)
            guard longest > maxDimension, longest > 0 else { return image }
            let scale = maxDimension / longest
            let targetSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = 1.0
            let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
            return renderer.image { _ in
                image.draw(in: CGRect(origin: .zero, size: targetSize))
            }
        }
    }

    @MainActor
    private static func topViewController() -> UIViewController? {
        let windowScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first

        var root = windowScene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
            ?? windowScene?.windows.first?.rootViewController
        while let presented = root?.presentedViewController {
            root = presented
        }
        return root
    }
}

@MainActor
private final class DocumentScanModalCoordinator: NSObject, VNDocumentCameraViewControllerDelegate {
    static var associatedKey: UInt8 = 0

    private var continuation: CheckedContinuation<[UIImage], Error>?
    private weak var presenter: UIViewController?

    init(continuation: CheckedContinuation<[UIImage], Error>, presenter: UIViewController) {
        self.continuation = continuation
        self.presenter = presenter
    }

    nonisolated func documentCameraViewController(
        _ controller: VNDocumentCameraViewController,
        didFinishWith scan: VNDocumentCameraScan
    ) {
        MainActor.assumeIsolated {
            let images = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
            controller.dismiss(animated: true) { [weak self] in
                self?.finish(with: .success(images))
            }
        }
    }

    nonisolated func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
        MainActor.assumeIsolated {
            controller.dismiss(animated: true) { [weak self] in
                self?.finish(with: .failure(SwiftScanError.cancelled))
            }
        }
    }

    nonisolated func documentCameraViewController(
        _ controller: VNDocumentCameraViewController,
        didFailWithError error: Error
    ) {
        MainActor.assumeIsolated {
            controller.dismiss(animated: true) { [weak self] in
                self?.finish(with: .failure(SwiftScanError.cameraUnavailable(reason: error.localizedDescription)))
            }
        }
    }

    private func finish(with result: Result<[UIImage], Error>) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(with: result)
    }
}
