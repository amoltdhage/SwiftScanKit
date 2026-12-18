import AVFoundation
import UIKit
@preconcurrency import Vision

/// High-level barcode and QR scanner supporting single-shot live capture, continuous streams,
/// and still-image detection.
public enum BarcodeScanner {

    /// Starts the camera and returns the first detected barcode matching `types`.
    ///
    /// Useful for headless or custom-triggered single-shot scans; for a ready-made UI,
    /// prefer ``BarcodeScannerView``.
    public static func scan(
        types: [Symbology] = Symbology.common,
        cameraPosition: CameraPosition = .back
    ) async throws -> Barcode {
        let session = CameraSession(
            config: CameraSessionConfig(
                position: cameraPosition,
                preset: .high,
                emitsVideoFrames: false,
                metadataObjectTypes: types.map(\.avMetadataObjectType)
            )
        )
        try await session.start()
        defer {
            Task { await session.stop() }
        }

        let stream = await session.metadataDetections()
        for await batch in stream {
            try Task.checkCancellation()
            for raw in batch {
                if let symbology = Symbology(avMetadataObjectType: raw.type), types.contains(symbology) {
                    return Barcode(
                        payloadString: raw.stringValue,
                        symbology: symbology,
                        bounds: raw.bounds
                    )
                }
            }
        }
        throw SwiftScanError.noBarcodeFound
    }

    /// Streams detected barcodes continuously from an active `CameraSession`.
    public static func stream(
        session: CameraSession,
        types: [Symbology] = Symbology.common
    ) async -> AsyncStream<[Barcode]> {
        await session.setMetadataObjectTypes(types.map(\.avMetadataObjectType))
        let rawStream = await session.metadataDetections()

        return AsyncStream { continuation in
            let task = Task {
                for await batch in rawStream {
                    if Task.isCancelled { break }
                    let mapped: [Barcode] = batch.compactMap { raw in
                        guard let symbology = Symbology(avMetadataObjectType: raw.type),
                              types.contains(symbology) else {
                            return nil
                        }
                        return Barcode(
                            payloadString: raw.stringValue,
                            symbology: symbology,
                            bounds: raw.bounds
                        )
                    }
                    if !mapped.isEmpty {
                        continuation.yield(mapped)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    /// Detects barcodes inside a still `UIImage` using Vision on a background worker queue.
    public static func scan(
        in image: UIImage,
        types: [Symbology] = Symbology.all
    ) async throws -> [Barcode] {
        guard let cgImage = image.cgImage else {
            throw SwiftScanError.lowQualityImage(reason: "Image has no backing CGImage bitmap.")
        }
        let orientation = Geometry.cgImageOrientation(from: image.imageOrientation)
        let targetSymbologies = types.map(\.vnBarcodeSymbology)

        return try await Task.detached(priority: .userInitiated) {
            let request = VNDetectBarcodesRequest()
            if !targetSymbologies.isEmpty {
                request.symbologies = targetSymbologies
            }
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            do {
                try handler.perform([request])
            } catch {
                throw SwiftScanError.parsingFailed(feature: "BarcodeScanner", reason: error.localizedDescription)
            }

            let observations = request.results ?? []
            let barcodes: [Barcode] = observations.compactMap { obs in
                guard let symbology = Symbology(vnSymbology: obs.symbology) else {
                    return nil
                }
                return Barcode(
                    payloadString: obs.payloadStringValue,
                    symbology: symbology,
                    bounds: Geometry.clampedNormalized(Geometry.visionRectToUIKit(obs.boundingBox)),
                    confidence: obs.confidence
                )
            }

            if barcodes.isEmpty {
                throw SwiftScanError.noBarcodeFound
            }
            return barcodes
        }.value
    }
}
