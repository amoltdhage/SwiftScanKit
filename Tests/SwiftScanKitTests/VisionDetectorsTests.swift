import CoreImage
import UIKit
import XCTest
@testable import SwiftScanKit

final class VisionDetectorsTests: XCTestCase {

    func testSymbologyBidirectionalMappings() {
        for symbology in Symbology.all {
            let avType = symbology.avMetadataObjectType
            XCTAssertEqual(Symbology(avMetadataObjectType: avType), symbology)

            let vnType = symbology.vnBarcodeSymbology
            XCTAssertEqual(Symbology(vnSymbology: vnType), symbology)
        }
    }

    func testBarcodeScannerDetectsGeneratedQRCode() async throws {
        let expectedPayload = "https://swiftscankit.dev/docs"
        let qrImage = try generateBarcodeImage(filterName: "CIQRCodeGenerator", payload: expectedPayload)

        let results: [Barcode]
        do {
            results = try await BarcodeScanner.scan(in: qrImage, types: [.qr])
        } catch let error as SwiftScanError {
            try skipIfSimulatorVisionUnavailable(error)
            throw error
        }

        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.symbology, .qr)
        XCTAssertEqual(results.first?.payloadString, expectedPayload)
        if let bounds = results.first?.bounds {
            XCTAssertGreaterThan(bounds.width, 0.2)
            XCTAssertGreaterThan(bounds.height, 0.2)
            XCTAssertGreaterThanOrEqual(bounds.minY, 0)
            XCTAssertLessThanOrEqual(bounds.maxY, 1)
        }
    }

    func testBarcodeScannerDetectsGeneratedCode128() async throws {
        let expectedPayload = "SSK-2026-CODE128"
        let barcodeImage = try generateBarcodeImage(filterName: "CICode128BarcodeGenerator", payload: expectedPayload)

        let results: [Barcode]
        do {
            results = try await BarcodeScanner.scan(in: barcodeImage, types: [.code128])
        } catch let error as SwiftScanError {
            try skipIfSimulatorVisionUnavailable(error)
            throw error
        }

        XCTAssertEqual(results.first?.symbology, .code128)
        XCTAssertEqual(results.first?.payloadString, expectedPayload)
    }

    func testBarcodeScannerDetectsGeneratedPDF417() async throws {
        let expectedPayload = "PDF417-AAMVA-READY"
        let pdfImage = try generateBarcodeImage(filterName: "CIPDF417BarcodeGenerator", payload: expectedPayload)

        let results: [Barcode]
        do {
            results = try await BarcodeScanner.scan(in: pdfImage, types: [.pdf417])
        } catch let error as SwiftScanError {
            try skipIfSimulatorVisionUnavailable(error)
            throw error
        }

        XCTAssertEqual(results.first?.symbology, .pdf417)
        XCTAssertEqual(results.first?.payloadString, expectedPayload)
    }

    func testBarcodeScannerBlankImageThrowsNoBarcodeFound() async throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 200))
        let blank = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
        }

        do {
            _ = try await BarcodeScanner.scan(in: blank)
            XCTFail("Expected noBarcodeFound error")
        } catch let error as SwiftScanError {
            try skipIfSimulatorVisionUnavailable(error)
            XCTAssertEqual(error, .noBarcodeFound)
        }
    }

    func testFaceDetectorHandlesBlankImageCleanly() async throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 200))
        let blank = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
        }

        do {
            let faces = try await FaceDetector.detect(in: blank)
            XCTAssertTrue(faces.isEmpty)
        } catch let error as SwiftScanError {
            try skipIfSimulatorVisionUnavailable(error)
            throw error
        }
    }

    func testBodyPoseDetectorHandlesBlankImageCleanly() async throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 200))
        let blank = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
        }

        do {
            _ = try await BodyPoseDetector.detect(in: blank)
            XCTFail("Expected parsingFailed when no body pose exists")
        } catch let error as SwiftScanError {
            try skipIfSimulatorVisionUnavailable(error)
            if case .parsingFailed(let feature, _) = error {
                XCTAssertEqual(feature, "BodyPoseDetector")
            } else {
                XCTFail("Unexpected SwiftScanError case: \(error)")
            }
        }
    }

    func testDocumentScannerBuildScannedPagesAppliesMaxPagesAndQuality() async {
        let size = CGSize(width: 3000, height: 1500)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        let bigImage = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }

        let config = DocumentScannerConfig(maxPages: 2, quality: .medium, autoRecognizeText: false)
        let pages = await DocumentScanner.buildScannedPages(from: [bigImage, bigImage, bigImage], config: config)

        XCTAssertEqual(pages.count, 2)
        XCTAssertEqual(pages[0].index, 0)
        XCTAssertEqual(pages[1].index, 1)
        XCTAssertEqual(pages[0].croppedImage?.size.width ?? 0, 2048, accuracy: 1.0)
        XCTAssertNil(pages[0].text)
    }

    // MARK: - Helpers

    private func skipIfSimulatorVisionUnavailable(_ error: SwiftScanError) throws {
        if case .parsingFailed(_, let reason) = error,
           reason.contains("inference context") || reason.contains("PkgInfo") {
            throw XCTSkip("Vision neural inference context unavailable in this simulator runtime: \(reason)")
        }
    }

    private func generateBarcodeImage(filterName: String, payload: String) throws -> UIImage {
        guard let filter = CIFilter(name: filterName) else {
            throw XCTSkip("CIFilter \(filterName) unavailable")
        }
        filter.setValue(Data(payload.utf8), forKey: "inputMessage")
        guard let outputImage = filter.outputImage else {
            throw XCTSkip("CIFilter produced no output image")
        }

        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
        let context = CIContext()
        let cgImage: CGImage?
        do {
            cgImage = context.createCGImage(scaled, from: scaled.extent)
        }
        guard let cgImage else {
            throw XCTSkip("Failed to render CGImage for \(filterName)")
        }

        let rawImage = UIImage(cgImage: cgImage)
        let canvasSize = CGSize(width: rawImage.size.width + 80, height: rawImage.size.height + 80)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        return UIGraphicsImageRenderer(size: canvasSize, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))
            rawImage.draw(at: CGPoint(x: 40, y: 40))
        }
    }
}
