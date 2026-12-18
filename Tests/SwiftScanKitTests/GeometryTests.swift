import XCTest
@testable import SwiftScanKit

final class GeometryTests: XCTestCase {

    func testVisionRectToUIKitTopAndBottomOriginFlip() {
        // Vision bottom-left: box sitting at bottom-left (y = 0, height = 0.2)
        // UIKit top-left: should sit at y = 0.8, height = 0.2
        let visionRect = CGRect(x: 0.1, y: 0.0, width: 0.3, height: 0.2)
        let uikit = Geometry.visionRectToUIKit(visionRect)

        XCTAssertEqual(uikit.origin.x, 0.1, accuracy: 0.0001)
        XCTAssertEqual(uikit.origin.y, 0.8, accuracy: 0.0001)
        XCTAssertEqual(uikit.size.width, 0.3, accuracy: 0.0001)
        XCTAssertEqual(uikit.size.height, 0.2, accuracy: 0.0001)
    }

    func testVisionRectToUIKitRoundTrip() {
        let original = CGRect(x: 0.17, y: 0.23, width: 0.41, height: 0.37)
        let converted = Geometry.visionRectToUIKit(original)
        let restored = Geometry.uikitRectToVision(converted)

        XCTAssertEqual(restored.origin.x, original.origin.x, accuracy: 0.0001)
        XCTAssertEqual(restored.origin.y, original.origin.y, accuracy: 0.0001)
        XCTAssertEqual(restored.size.width, original.size.width, accuracy: 0.0001)
        XCTAssertEqual(restored.size.height, original.size.height, accuracy: 0.0001)
    }

    func testVisionPointRoundTrip() {
        let visionPoint = CGPoint(x: 0.25, y: 0.85)
        let uikit = Geometry.visionPointToUIKit(visionPoint)
        XCTAssertEqual(uikit.x, 0.25, accuracy: 0.0001)
        XCTAssertEqual(uikit.y, 0.15, accuracy: 0.0001)

        let back = Geometry.uikitPointToVision(uikit)
        XCTAssertEqual(back.x, visionPoint.x, accuracy: 0.0001)
        XCTAssertEqual(back.y, visionPoint.y, accuracy: 0.0001)
    }

    func testClampingOutOfBoundsRectAndPoint() {
        let outRect = CGRect(x: -0.2, y: 0.8, width: 1.5, height: 0.5)
        let clampedRect = Geometry.clampedNormalized(outRect)
        XCTAssertEqual(clampedRect.minX, 0.0, accuracy: 0.0001)
        XCTAssertEqual(clampedRect.minY, 0.8, accuracy: 0.0001)
        XCTAssertEqual(clampedRect.maxX, 1.0, accuracy: 0.0001)
        XCTAssertEqual(clampedRect.maxY, 1.0, accuracy: 0.0001)

        let clampedPoint = Geometry.clampedNormalized(CGPoint(x: -0.5, y: 1.4))
        XCTAssertEqual(clampedPoint.x, 0.0, accuracy: 0.0001)
        XCTAssertEqual(clampedPoint.y, 1.0, accuracy: 0.0001)
    }

    func testDenormalizeAndNormalizeRoundTrip() {
        let container = CGSize(width: 1200, height: 800)
        let norm = CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25)
        let pixels = Geometry.denormalize(norm, in: container)
        XCTAssertEqual(pixels, CGRect(x: 300, y: 400, width: 600, height: 200))

        let back = Geometry.normalize(pixels, in: container)
        XCTAssertEqual(back.origin.x, norm.origin.x, accuracy: 0.0001)
        XCTAssertEqual(back.origin.y, norm.origin.y, accuracy: 0.0001)
        XCTAssertEqual(back.width, norm.width, accuracy: 0.0001)
        XCTAssertEqual(back.height, norm.height, accuracy: 0.0001)
    }

    func testAspectFitProjectionLandscapeImageInPortraitContainer() {
        // 200x100 image inside 100x200 container => aspectFit renders 100x50 centered vertically (y = 75..125)
        let imageSize = CGSize(width: 200, height: 100)
        let containerSize = CGSize(width: 100, height: 200)

        let frame = Geometry.renderedFrame(for: imageSize, in: containerSize, contentMode: .aspectFit)
        XCTAssertEqual(frame.origin.x, 0, accuracy: 0.001)
        XCTAssertEqual(frame.origin.y, 75, accuracy: 0.001)
        XCTAssertEqual(frame.width, 100, accuracy: 0.001)
        XCTAssertEqual(frame.height, 50, accuracy: 0.001)

        let projected = Geometry.projectNormalizedRect(
            CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5),
            imageSize: imageSize,
            in: containerSize,
            contentMode: .aspectFit
        )
        XCTAssertEqual(projected.origin.x, 50, accuracy: 0.001)
        XCTAssertEqual(projected.origin.y, 100, accuracy: 0.001)
        XCTAssertEqual(projected.width, 50, accuracy: 0.001)
        XCTAssertEqual(projected.height, 25, accuracy: 0.001)
    }

    func testAspectFillProjectionPortraitImageInSquareContainer() {
        let imageSize = CGSize(width: 100, height: 200)
        let containerSize = CGSize(width: 100, height: 100)

        let frame = Geometry.renderedFrame(for: imageSize, in: containerSize, contentMode: .aspectFill)
        XCTAssertEqual(frame.origin.x, 0, accuracy: 0.001)
        XCTAssertEqual(frame.origin.y, -50, accuracy: 0.001)
        XCTAssertEqual(frame.width, 100, accuracy: 0.001)
        XCTAssertEqual(frame.height, 200, accuracy: 0.001)
    }

    func testCGImageOrientationMappingAllCases() {
        XCTAssertEqual(Geometry.cgImageOrientation(from: .up), .up)
        XCTAssertEqual(Geometry.cgImageOrientation(from: .down), .down)
        XCTAssertEqual(Geometry.cgImageOrientation(from: .left), .left)
        XCTAssertEqual(Geometry.cgImageOrientation(from: .right), .right)
        XCTAssertEqual(Geometry.cgImageOrientation(from: .upMirrored), .upMirrored)
        XCTAssertEqual(Geometry.cgImageOrientation(from: .downMirrored), .downMirrored)
        XCTAssertEqual(Geometry.cgImageOrientation(from: .leftMirrored), .leftMirrored)
        XCTAssertEqual(Geometry.cgImageOrientation(from: .rightMirrored), .rightMirrored)
    }

    func testOrientationCoordinatorTransformsAllFourOrientations() {
        let raw = CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4)

        let landscapeRight = OrientationCoordinator.rotateNormalizedRect(raw, for: .landscapeRight)
        XCTAssertEqual(landscapeRight.origin.x, 0.1, accuracy: 0.0001)
        XCTAssertEqual(landscapeRight.origin.y, 0.2, accuracy: 0.0001)

        let portrait = OrientationCoordinator.rotateNormalizedRect(raw, for: .portrait)
        XCTAssertEqual(portrait.width, 0.4, accuracy: 0.0001)
        XCTAssertEqual(portrait.height, 0.3, accuracy: 0.0001)
        XCTAssertEqual(portrait.origin.x, 0.4, accuracy: 0.0001)
        XCTAssertEqual(portrait.origin.y, 0.1, accuracy: 0.0001)

        let landscapeLeft = OrientationCoordinator.rotateNormalizedRect(raw, for: .landscapeLeft)
        XCTAssertEqual(landscapeLeft.origin.x, 0.6, accuracy: 0.0001)
        XCTAssertEqual(landscapeLeft.origin.y, 0.4, accuracy: 0.0001)

        let mirroredPortrait = OrientationCoordinator.rotateNormalizedRect(raw, for: .portrait, mirrored: true)
        XCTAssertEqual(mirroredPortrait.origin.x, 1.0 - portrait.maxX, accuracy: 0.0001)
    }
}
