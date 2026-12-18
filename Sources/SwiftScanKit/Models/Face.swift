import CoreGraphics
import Foundation

/// Normalized facial landmark point sets in top-left `[0, 1]` image coordinates.
public struct FaceLandmarks: Sendable, Equatable {
    public let leftEye: [CGPoint]
    public let rightEye: [CGPoint]
    public let leftEyebrow: [CGPoint]
    public let rightEyebrow: [CGPoint]
    public let nose: [CGPoint]
    public let noseCrest: [CGPoint]
    public let outerLips: [CGPoint]
    public let innerLips: [CGPoint]
    public let faceContour: [CGPoint]
    public let leftPupil: [CGPoint]
    public let rightPupil: [CGPoint]

    public init(
        leftEye: [CGPoint] = [],
        rightEye: [CGPoint] = [],
        leftEyebrow: [CGPoint] = [],
        rightEyebrow: [CGPoint] = [],
        nose: [CGPoint] = [],
        noseCrest: [CGPoint] = [],
        outerLips: [CGPoint] = [],
        innerLips: [CGPoint] = [],
        faceContour: [CGPoint] = [],
        leftPupil: [CGPoint] = [],
        rightPupil: [CGPoint] = []
    ) {
        self.leftEye = leftEye
        self.rightEye = rightEye
        self.leftEyebrow = leftEyebrow
        self.rightEyebrow = rightEyebrow
        self.nose = nose
        self.noseCrest = noseCrest
        self.outerLips = outerLips
        self.innerLips = innerLips
        self.faceContour = faceContour
        self.leftPupil = leftPupil
        self.rightPupil = rightPupil
    }

    /// All non-empty landmark point groups for convenience drawing.
    public var allRegions: [[CGPoint]] {
        [
            faceContour,
            leftEyebrow,
            rightEyebrow,
            leftEye,
            rightEye,
            leftPupil,
            rightPupil,
            nose,
            noseCrest,
            outerLips,
            innerLips
        ].filter { !$0.isEmpty }
    }
}

/// A detected human face with normalized coordinates, orientation angles, quality, and landmarks.
public struct Face: Sendable, Equatable, Identifiable {
    public let id: UUID
    /// Normalized `[0, 1]` bounding box in top-left image coordinates.
    public let boundingBox: CGRect
    /// Detection confidence in `[0, 1]`.
    public let confidence: Float
    /// Head roll angle in radians, if reported by Vision.
    public let roll: Double?
    /// Head yaw angle in radians, if reported by Vision.
    public let yaw: Double?
    /// Head pitch angle in radians, if reported by Vision.
    public let pitch: Double?
    /// Optional capture quality score in `[0, 1]` (available when quality evaluation is enabled).
    public let captureQuality: Float?
    /// Optional facial landmark point groups.
    public let landmarks: FaceLandmarks?

    public init(
        id: UUID = UUID(),
        boundingBox: CGRect,
        confidence: Float,
        roll: Double? = nil,
        yaw: Double? = nil,
        pitch: Double? = nil,
        captureQuality: Float? = nil,
        landmarks: FaceLandmarks? = nil
    ) {
        self.id = id
        self.boundingBox = boundingBox
        self.confidence = confidence
        self.roll = roll
        self.yaw = yaw
        self.pitch = pitch
        self.captureQuality = captureQuality
        self.landmarks = landmarks
    }
}
