import CoreGraphics
import Foundation
import Vision

/// A detected human body joint in normalized top-left `[0, 1]` image coordinates.
public struct PoseJoint: Sendable, Equatable {
    /// Joint location normalized to `[0, 1]` with top-left origin.
    public let point: CGPoint
    /// Detection confidence in `[0, 1]`.
    public let confidence: Float

    public init(point: CGPoint, confidence: Float) {
        self.point = point
        self.confidence = confidence
    }
}

/// Detected 2D human body pose containing up to 19 recognized joints.
public struct Pose: Sendable, Equatable, Identifiable {
    public let id: UUID
    /// Map of recognized Vision joint names to normalized coordinates and confidence values.
    public let joints: [VNHumanBodyPoseObservation.JointName: PoseJoint]

    public init(
        id: UUID = UUID(),
        joints: [VNHumanBodyPoseObservation.JointName: PoseJoint]
    ) {
        self.id = id
        self.joints = joints
    }

    /// Returns the normalized top-left `[0, 1]` coordinate for `jointName` if above `minimumConfidence`.
    public func joint(
        _ jointName: VNHumanBodyPoseObservation.JointName,
        minimumConfidence: Float = 0.1
    ) -> CGPoint? {
        guard let joint = joints[jointName], joint.confidence >= minimumConfidence else {
            return nil
        }
        return joint.point
    }

    /// Returns the detection confidence for `jointName`, or `0` if not present.
    public func confidence(_ jointName: VNHumanBodyPoseObservation.JointName) -> Float {
        joints[jointName]?.confidence ?? 0
    }

    /// Standard anatomical limb connections for rendering skeleton overlays.
    public static let skeletonConnections: [(VNHumanBodyPoseObservation.JointName, VNHumanBodyPoseObservation.JointName)] = [
        (.nose, .neck),
        (.nose, .leftEye),
        (.nose, .rightEye),
        (.leftEye, .leftEar),
        (.rightEye, .rightEar),
        (.neck, .leftShoulder),
        (.neck, .rightShoulder),
        (.leftShoulder, .leftElbow),
        (.leftElbow, .leftWrist),
        (.rightShoulder, .rightElbow),
        (.rightElbow, .rightWrist),
        (.neck, .root),
        (.leftShoulder, .leftHip),
        (.rightShoulder, .rightHip),
        (.root, .leftHip),
        (.root, .rightHip),
        (.leftHip, .leftKnee),
        (.leftKnee, .leftAnkle),
        (.rightHip, .rightKnee),
        (.rightKnee, .rightAnkle)
    ]
}
