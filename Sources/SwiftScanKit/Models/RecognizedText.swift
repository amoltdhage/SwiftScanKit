import CoreGraphics
import Foundation

/// A single recognized word with its normalized top-left `[0, 1]` bounding box.
public struct TextWord: Sendable, Equatable, Hashable, Identifiable {
    public let id: UUID
    /// Recognized word string.
    public let text: String
    /// Normalized bounding box in top-left `[0, 1]` image coordinates.
    public let boundingBox: CGRect
    /// Recognition confidence in `[0, 1]`.
    public let confidence: Float

    public init(
        id: UUID = UUID(),
        text: String,
        boundingBox: CGRect,
        confidence: Float
    ) {
        self.id = id
        self.text = text
        self.boundingBox = boundingBox
        self.confidence = confidence
    }
}

/// A recognized line of text containing ordered words.
public struct TextLine: Sendable, Equatable, Hashable, Identifiable {
    public let id: UUID
    /// Full text of the line.
    public let text: String
    /// Words contained within the line, ordered left-to-right.
    public let words: [TextWord]
    /// Normalized bounding box in top-left `[0, 1]` image coordinates.
    public let boundingBox: CGRect
    /// Recognition confidence in `[0, 1]`.
    public let confidence: Float

    public init(
        id: UUID = UUID(),
        text: String,
        words: [TextWord],
        boundingBox: CGRect,
        confidence: Float
    ) {
        self.id = id
        self.text = text
        self.words = words
        self.boundingBox = boundingBox
        self.confidence = confidence
    }
}

/// A logical block (paragraph or grouped region) of recognized text lines.
public struct TextBlock: Sendable, Equatable, Hashable, Identifiable {
    public let id: UUID
    /// Lines belonging to this block, ordered top-to-bottom.
    public let lines: [TextLine]
    /// Normalized bounding box enclosing all lines in top-left `[0, 1]` coordinates.
    public let boundingBox: CGRect
    /// Average confidence across lines in this block.
    public let confidence: Float

    /// Combined text of all lines joined by newlines.
    public var text: String {
        lines.map(\.text).joined(separator: "\n")
    }

    public init(
        id: UUID = UUID(),
        lines: [TextLine],
        boundingBox: CGRect? = nil,
        confidence: Float? = nil
    ) {
        self.id = id
        self.lines = lines
        if let boundingBox {
            self.boundingBox = boundingBox
        } else {
            self.boundingBox = TextBlock.unionRect(for: lines.map(\.boundingBox))
        }
        if let confidence {
            self.confidence = confidence
        } else if lines.isEmpty {
            self.confidence = 0
        } else {
            self.confidence = lines.map(\.confidence).reduce(0, +) / Float(lines.count)
        }
    }

    private static func unionRect(for rects: [CGRect]) -> CGRect {
        guard var current = rects.first else { return .zero }
        for rect in rects.dropFirst() {
            current = current.union(rect)
        }
        return current
    }
}

/// Structured OCR output: `document > block > line > word`.
public struct RecognizedText: Sendable, Equatable {
    /// Complete recognized document text.
    public let text: String
    /// Grouped text blocks ordered top-to-bottom.
    public let blocks: [TextBlock]
    /// Languages requested for recognition.
    public let languages: [String]

    /// Flattened list of all lines across all blocks.
    public var lines: [TextLine] {
        blocks.flatMap(\.lines)
    }

    /// Flattened list of all words across all blocks and lines.
    public var words: [TextWord] {
        lines.flatMap(\.words)
    }

    /// Mean confidence across all recognized lines in `[0, 1]`.
    public var averageConfidence: Float {
        let allLines = lines
        guard !allLines.isEmpty else { return 0 }
        return allLines.map(\.confidence).reduce(0, +) / Float(allLines.count)
    }

    public init(text: String, blocks: [TextBlock], languages: [String] = []) {
        self.text = text
        self.blocks = blocks
        self.languages = languages
    }

    /// Builds a `RecognizedText` instance from plain text lines (useful for testing and parser pipelines).
    public init(plainText: String, languages: [String] = ["en-US"]) {
        let rawLines = plainText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        let total = max(rawLines.count, 1)
        let textLines: [TextLine] = rawLines.enumerated().map { index, lineText in
            let y = CGFloat(index) / CGFloat(total)
            let height = 1.0 / CGFloat(total)
            let lineBox = CGRect(x: 0.05, y: y, width: 0.9, height: height * 0.8)
            let rawWords = lineText.split(whereSeparator: \.isWhitespace).map(String.init)
            let wordCount = max(rawWords.count, 1)
            let words = rawWords.enumerated().map { wordIndex, word in
                let wordWidth = lineBox.width / CGFloat(wordCount)
                let wordBox = CGRect(
                    x: lineBox.minX + CGFloat(wordIndex) * wordWidth,
                    y: lineBox.minY,
                    width: wordWidth * 0.9,
                    height: lineBox.height
                )
                return TextWord(text: word, boundingBox: wordBox, confidence: 1.0)
            }
            return TextLine(text: lineText, words: words, boundingBox: lineBox, confidence: 1.0)
        }

        let block = TextBlock(lines: textLines)
        self.init(
            text: rawLines.joined(separator: "\n"),
            blocks: textLines.isEmpty ? [] : [block],
            languages: languages
        )
    }
}
