import UIKit
@preconcurrency import Vision

/// On-device Optical Character Recognition (OCR) built on Apple's Vision framework.
public enum TextRecognizer {

    /// Recognizes text inside a `UIImage` using the requested languages and accurate recognition.
    public static func recognize(
        in image: UIImage,
        languages: [ScanLanguage] = [.english]
    ) async throws -> RecognizedText {
        let config = TextRecognizerConfig(
            recognitionLevel: .accurate,
            languages: languages
        )
        return try await recognize(in: image, config: config)
    }

    /// Recognizes text inside a `UIImage` using a full `TextRecognizerConfig`.
    public static func recognize(
        in image: UIImage,
        config: TextRecognizerConfig
    ) async throws -> RecognizedText {
        guard let cgImage = image.cgImage else {
            throw SwiftScanError.lowQualityImage(reason: "Image has no backing CGImage bitmap.")
        }
        let orientation = Geometry.cgImageOrientation(from: image.imageOrientation)

        return try await Task.detached(priority: .userInitiated) {
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            return try performRecognition(handler: handler, config: config)
        }.value
    }

    /// Recognizes text inside a live `CameraFrame` (typically configured with `.fast` recognition).
    public static func recognize(
        in frame: CameraFrame,
        config: TextRecognizerConfig = TextRecognizerConfig(recognitionLevel: .fast)
    ) async throws -> RecognizedText {
        return try await Task.detached(priority: .userInitiated) {
            let handler = VNImageRequestHandler(
                cvPixelBuffer: frame.pixelBuffer,
                orientation: frame.orientation,
                options: [:]
            )
            return try performRecognition(handler: handler, config: config)
        }.value
    }

    // MARK: - Vision Execution & Hierarchy Mapping

    private static func performRecognition(
        handler: VNImageRequestHandler,
        config: TextRecognizerConfig
    ) throws -> RecognizedText {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = config.recognitionLevel.vnLevel
        request.usesLanguageCorrection = config.usesLanguageCorrection
        request.minimumTextHeight = config.minimumTextHeight

        if !config.languages.isEmpty {
            request.recognitionLanguages = config.languages.map(\.identifier)
        }
        request.automaticallyDetectsLanguage = config.automaticallyDetectsLanguage

        do {
            try handler.perform([request])
        } catch {
            throw SwiftScanError.parsingFailed(feature: "TextRecognizer", reason: error.localizedDescription)
        }

        let observations = request.results ?? []
        guard !observations.isEmpty else {
            throw SwiftScanError.noTextFound
        }

        let lines: [TextLine] = observations.compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let trimmed = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }

            let lineBox = Geometry.clampedNormalized(Geometry.visionRectToUIKit(observation.boundingBox))
            let words = extractWords(from: candidate, fallbackLineBox: lineBox)

            return TextLine(
                text: candidate.string,
                words: words,
                boundingBox: lineBox,
                confidence: candidate.confidence
            )
        }

        guard !lines.isEmpty else {
            throw SwiftScanError.noTextFound
        }

        let sortedLines = sortReadingOrder(lines)
        let blocks = groupLinesIntoBlocks(sortedLines)
        let fullText = blocks.map(\.text).joined(separator: "\n\n")

        return RecognizedText(
            text: fullText,
            blocks: blocks,
            languages: config.languages.map(\.identifier)
        )
    }

    private static func extractWords(from candidate: VNRecognizedText, fallbackLineBox: CGRect) -> [TextWord] {
        let string = candidate.string
        var words: [TextWord] = []

        var currentIndex = string.startIndex
        while currentIndex < string.endIndex {
            // Skip whitespace
            while currentIndex < string.endIndex, string[currentIndex].isWhitespace {
                currentIndex = string.index(after: currentIndex)
            }
            guard currentIndex < string.endIndex else { break }

            var endIndex = currentIndex
            while endIndex < string.endIndex, !string[endIndex].isWhitespace {
                endIndex = string.index(after: endIndex)
            }

            let wordString = String(string[currentIndex..<endIndex])
            let range = currentIndex..<endIndex
            let box: CGRect
            if let rectObs = try? candidate.boundingBox(for: range) {
                box = Geometry.clampedNormalized(Geometry.visionRectToUIKit(rectObs.boundingBox))
            } else {
                box = fallbackLineBox
            }

            words.append(TextWord(
                text: wordString,
                boundingBox: box,
                confidence: candidate.confidence
            ))
            currentIndex = endIndex
        }

        return words
    }

    private static func sortReadingOrder(_ lines: [TextLine]) -> [TextLine] {
        lines.sorted { lhs, rhs in
            let rowTolerance = max(min(lhs.boundingBox.height, rhs.boundingBox.height) * 0.5, 0.012)
            if abs(lhs.boundingBox.midY - rhs.boundingBox.midY) <= rowTolerance {
                return lhs.boundingBox.minX < rhs.boundingBox.minX
            }
            return lhs.boundingBox.minY < rhs.boundingBox.minY
        }
    }

    /// Groups lines into visual blocks based on vertical spacing and horizontal alignment.
    static func groupLinesIntoBlocks(_ sortedLines: [TextLine]) -> [TextBlock] {
        guard !sortedLines.isEmpty else { return [] }

        var blocks: [TextBlock] = []
        var currentGroup: [TextLine] = [sortedLines[0]]

        for line in sortedLines.dropFirst() {
            guard let previous = currentGroup.last else { continue }
            let verticalGap = line.boundingBox.minY - previous.boundingBox.maxY
            let lineHeight = max(previous.boundingBox.height, line.boundingBox.height, 0.015)

            // Same row (multi-column gap) or close vertical spacing stays in block unless separated widely.
            let isSameRow = abs(line.boundingBox.midY - previous.boundingBox.midY) <= lineHeight * 0.5
            let isCloseVertically = verticalGap <= lineHeight * 1.4

            if isSameRow || isCloseVertically {
                currentGroup.append(line)
            } else {
                blocks.append(TextBlock(lines: currentGroup))
                currentGroup = [line]
            }
        }

        if !currentGroup.isEmpty {
            blocks.append(TextBlock(lines: currentGroup))
        }
        return blocks
    }
}
