import AVFoundation
import UIKit
import XCTest
@testable import SwiftScanKit

final class CoreTests: XCTestCase {

    func testScanDeduplicatorSuppressesWithinWindowAndEmitsAfterExpiry() {
        var deduplicator = ScanDeduplicator(interval: 1.5)
        let t0 = Date(timeIntervalSince1970: 1000)

        XCTAssertTrue(deduplicator.shouldEmit(key: "qr:hello", at: t0))
        XCTAssertFalse(deduplicator.shouldEmit(key: "qr:hello", at: t0.addingTimeInterval(0.5)))
        XCTAssertTrue(deduplicator.shouldEmit(key: "qr:other", at: t0.addingTimeInterval(0.5)))
        XCTAssertTrue(deduplicator.shouldEmit(key: "qr:hello", at: t0.addingTimeInterval(1.6)))

        deduplicator.reset()
        XCTAssertTrue(deduplicator.shouldEmit(key: "qr:hello", at: t0.addingTimeInterval(1.7)))
    }

    func testFrameThrottleGatesByInterval() {
        var throttle = FrameThrottle(interval: 0.45)
        let t0 = Date(timeIntervalSince1970: 2000)

        XCTAssertTrue(throttle.shouldProcess(at: t0))
        XCTAssertFalse(throttle.shouldProcess(at: t0.addingTimeInterval(0.2)))
        XCTAssertTrue(throttle.shouldProcess(at: t0.addingTimeInterval(0.45)))

        throttle.reset()
        XCTAssertTrue(throttle.shouldProcess(at: t0.addingTimeInterval(0.46)))
    }

    func testScanOrientationConversionsAndAngles() {
        XCTAssertEqual(ScanOrientation(interfaceOrientation: .portrait), .portrait)
        XCTAssertEqual(ScanOrientation(interfaceOrientation: .portraitUpsideDown), .portraitUpsideDown)
        XCTAssertEqual(ScanOrientation(interfaceOrientation: .landscapeLeft), .landscapeLeft)
        XCTAssertEqual(ScanOrientation(interfaceOrientation: .landscapeRight), .landscapeRight)

        XCTAssertEqual(ScanOrientation(deviceOrientation: .landscapeLeft), .landscapeRight)
        XCTAssertEqual(ScanOrientation(deviceOrientation: .landscapeRight), .landscapeLeft)
        XCTAssertEqual(ScanOrientation(deviceOrientation: .faceUp), .portrait)

        XCTAssertEqual(ScanOrientation.portrait.rotationAngleDegrees, 90)
        XCTAssertEqual(ScanOrientation.portraitUpsideDown.rotationAngleDegrees, 270)
        XCTAssertEqual(ScanOrientation.landscapeLeft.rotationAngleDegrees, 180)
        XCTAssertEqual(ScanOrientation.landscapeRight.rotationAngleDegrees, 0)

        XCTAssertEqual(ScanOrientation.portrait.cgImagePropertyOrientation(isFrontCamera: false), .right)
        XCTAssertEqual(ScanOrientation.portrait.cgImagePropertyOrientation(isFrontCamera: true), .leftMirrored)
        XCTAssertEqual(ScanOrientation.landscapeRight.cgImagePropertyOrientation(isFrontCamera: false), .up)
        XCTAssertEqual(ScanOrientation.landscapeRight.cgImagePropertyOrientation(isFrontCamera: true), .upMirrored)
    }

    func testConfigDefaultsAndPermissionTypes() {
        let camConfig = CameraSessionConfig()
        XCTAssertEqual(camConfig.position, .back)
        XCTAssertTrue(camConfig.emitsVideoFrames)

        let barcodeConfig = BarcodeScannerConfig()
        XCTAssertEqual(barcodeConfig.symbologies, Symbology.common)
        XCTAssertTrue(barcodeConfig.enablesHaptics)
        XCTAssertEqual(barcodeConfig.deduplicationInterval, 1.5)

        let faceConfig = FaceDetectorConfig()
        XCTAssertTrue(faceConfig.detectLandmarks)
        XCTAssertFalse(faceConfig.evaluateCaptureQuality)

        XCTAssertEqual(PermissionResource.camera.displayName, "Camera")
        XCTAssertEqual(PermissionResource.microphone.displayName, "Microphone")
        XCTAssertEqual(PermissionResource.photos.displayName, "Photo Library")
        XCTAssertTrue(PermissionStatus.authorized.isAuthorized)
        XCTAssertFalse(PermissionStatus.denied.isAuthorized)
    }
}
