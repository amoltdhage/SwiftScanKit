import UIKit
import XCTest
@testable import SwiftScanKit

final class RecognizedTextTests: XCTestCase {

    func testPlainTextInitializerCreatesFullHierarchy() {
        let recognized = RecognizedText(plainText: "Hello SwiftScanKit\nLine Two Here")

        XCTAssertEqual(recognized.blocks.count, 1)
        XCTAssertEqual(recognized.lines.count, 2)
        XCTAssertEqual(recognized.words.count, 5)
        XCTAssertEqual(recognized.lines[0].words.map(\.text), ["Hello", "SwiftScanKit"])
        XCTAssertEqual(recognized.lines[1].words.map(\.text), ["Line", "Two", "Here"])
        XCTAssertEqual(recognized.averageConfidence, 1.0, accuracy: 0.001)
        XCTAssertTrue(recognized.lines[0].boundingBox.minY < recognized.lines[1].boundingBox.minY)
    }

    func testGroupLinesIntoBlocksSeparatesDistantParagraphs() {
        let line1 = TextLine(text: "Header", words: [], boundingBox: CGRect(x: 0.1, y: 0.1, width: 0.5, height: 0.04), confidence: 0.9)
        let line2 = TextLine(text: "Subheader", words: [], boundingBox: CGRect(x: 0.1, y: 0.15, width: 0.5, height: 0.04), confidence: 0.9)
        let line3 = TextLine(text: "Distant Footer", words: [], boundingBox: CGRect(x: 0.1, y: 0.70, width: 0.5, height: 0.04), confidence: 0.9)

        let blocks = TextRecognizer.groupLinesIntoBlocks([line1, line2, line3])
        XCTAssertEqual(blocks.count, 2)
        XCTAssertEqual(blocks[0].lines.count, 2)
        XCTAssertEqual(blocks[1].lines.count, 1)
        XCTAssertEqual(blocks[0].text, "Header\nSubheader")
    }

    func testRecognizeTextFromRenderedImage() async throws {
        let image = renderTextImage(lines: ["SWIFTSCANKIT OCR", "Invoice Total: 1450"])
        let result = try await TextRecognizer.recognize(in: image, languages: [.english])

        XCTAssertTrue(result.text.uppercased().contains("SWIFTSCANKIT"))
        XCTAssertTrue(result.text.contains("1450"))
        XCTAssertFalse(result.blocks.isEmpty)
        XCTAssertFalse(result.words.isEmpty)

        for line in result.lines {
            XCTAssertGreaterThanOrEqual(line.boundingBox.minX, 0)
            XCTAssertLessThanOrEqual(line.boundingBox.maxX, 1)
            XCTAssertGreaterThanOrEqual(line.boundingBox.minY, 0)
            XCTAssertLessThanOrEqual(line.boundingBox.maxY, 1)
        }
    }

    func testRecognizeBlankImageThrowsNoTextFound() async {
        let blank = renderTextImage(lines: [])
        do {
            _ = try await TextRecognizer.recognize(in: blank)
            XCTFail("Expected noTextFound error")
        } catch let error as SwiftScanError {
            XCTAssertEqual(error, .noTextFound)
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testSwiftScanErrorDescriptionsAndSuggestions() {
        let errors: [SwiftScanError] = [
            .permissionDenied(.camera),
            .cameraUnavailable(reason: "No rear lens"),
            .noTextFound,
            .noBarcodeFound,
            .lowQualityImage(reason: "Blurry"),
            .parsingFailed(feature: "IDCard", reason: "Invalid checksum"),
            .cancelled,
            .unsupportedFeature(device: "Simulator")
        ]
        for error in errors {
            XCTAssertNotNil(error.errorDescription)
        }
        XCTAssertNotNil(SwiftScanError.permissionDenied(.camera).recoverySuggestion)
        XCTAssertNil(SwiftScanError.cancelled.recoverySuggestion)
    }

    // MARK: - Helpers

    private func renderTextImage(lines: [String]) -> UIImage {
        let size = CGSize(width: 900, height: 400)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 42, weight: .semibold),
                .foregroundColor: UIColor.black
            ]
            for (idx, line) in lines.enumerated() {
                let point = CGPoint(x: 60, y: 80 + idx * 90)
                (line as NSString).draw(at: point, withAttributes: attrs)
            }
        }
    }
}
