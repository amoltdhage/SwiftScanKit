import SwiftUI
import UIKit
import XCTest
import SwiftScanKit

/// Compiles every public API snippet from Architecture §3 to ensure the public contract remains intact.
final class PublicAPIContractTests: XCTestCase {

    @MainActor
    func testSwiftUISnippetsCompile() {
        let docView = DocumentScannerView { (_: Result<[ScannedPage], SwiftScanError>) in }
        XCTAssertNotNil(docView)

        let barcodeView = BarcodeScannerView(symbologies: [.qr, .code128]) { (_: Barcode) in }
        XCTAssertNotNil(barcodeView)

        let liveTextView = LiveTextView(languages: [.english]) { (_: RecognizedText) in }
        XCTAssertNotNil(liveTextView)

        let image = UIImage()
        let pose = Pose(joints: [.leftWrist: PoseJoint(point: CGPoint(x: 0.5, y: 0.5), confidence: 0.9)])
        let poseOverlay = PoseOverlayView(image: image, pose: pose)
        XCTAssertNotNil(poseOverlay)
        XCTAssertEqual(pose.joint(.leftWrist), CGPoint(x: 0.5, y: 0.5))
        XCTAssertEqual(pose.confidence(.leftWrist), 0.9, accuracy: 0.001)

        let faceOverlay = FaceOverlayView(image: image, faces: [])
        XCTAssertNotNil(faceOverlay)
    }

    func testAsyncSignaturesAndModelsCompile() {
        // Verify async function references type-check cleanly
        let _: (Int?, DocumentScanQuality, Bool) async throws -> [ScannedPage] = DocumentScanner.scan(maxPages:quality:autoRecognizeText:)
        let _: (UIImage, [ScanLanguage]) async throws -> RecognizedText = TextRecognizer.recognize(in:languages:)
        let _: (UIImage, TextRecognizerConfig) async throws -> RecognizedText = TextRecognizer.recognize(in:config:)
        let _: ([Symbology], CameraPosition) async throws -> Barcode = BarcodeScanner.scan(types:cameraPosition:)
        let _: (UIImage, [Symbology]) async throws -> [Barcode] = BarcodeScanner.scan(in:types:)
        let _: (UIImage, FaceDetectorConfig) async throws -> [Face] = FaceDetector.detect(in:config:)
        let _: (UIImage) async throws -> Pose = BodyPoseDetector.detect(in:)
        let _: (UIImage, [ScanLanguage]) async throws -> BusinessCard = BusinessCardParser.parse(image:languages:)
        let _: (String) throws -> IDCard = IDCardParser.parse(aamva:)
        let _: (UIImage, IDCardProfile, [ScanLanguage]) async throws -> IDCard = IDCardParser.parse(image:profile:languages:)

        var ocrConfig = TextRecognizerConfig()
        ocrConfig.recognitionLevel = .accurate
        ocrConfig.usesLanguageCorrection = true
        XCTAssertEqual(ocrConfig.recognitionLevel, .accurate)
        XCTAssertEqual(SwiftScanKit.version, "1.0.0")
    }
}
