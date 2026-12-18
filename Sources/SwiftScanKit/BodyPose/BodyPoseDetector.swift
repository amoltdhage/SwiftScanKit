import UIKit
@preconcurrency import Vision

/// On-device 2D human body pose detector returning normalized joint positions.
public enum BodyPoseDetector {

    /// Detects the primary human body pose in `image`.
    ///
    /// Throws ``SwiftScanError/parsingFailed(feature:reason:)`` if no human body pose is detected.
    public static func detect(in image: UIImage) async throws -> Pose {
        let poses = try await detectAll(in: image)
        guard let primary = poses.first else {
            throw SwiftScanError.parsingFailed(feature: "BodyPoseDetector", reason: "No human body pose detected in image.")
        }
        return primary
    }

    /// Detects all human body poses visible in `image`.
    public static func detectAll(in image: UIImage) async throws -> [Pose] {
        guard let cgImage = image.cgImage else {
            throw SwiftScanError.lowQualityImage(reason: "Image has no backing CGImage bitmap.")
        }
        let orientation = Geometry.cgImageOrientation(from: image.imageOrientation)

        return try await Task.detached(priority: .userInitiated) {
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            return try performDetection(handler: handler)
        }.value
    }

    /// Detects all human body poses in a live `CameraFrame`.
    public static func detectAll(in frame: CameraFrame) async throws -> [Pose] {
        return try await Task.detached(priority: .userInitiated) {
            let handler = VNImageRequestHandler(
                cvPixelBuffer: frame.pixelBuffer,
                orientation: frame.orientation,
                options: [:]
            )
            return try performDetection(handler: handler)
        }.value
    }

    private static func performDetection(handler: VNImageRequestHandler) throws -> [Pose] {
        let request = VNDetectHumanBodyPoseRequest()
        do {
            try handler.perform([request])
        } catch {
            throw SwiftScanError.parsingFailed(feature: "BodyPoseDetector", reason: error.localizedDescription)
        }

        let observations = request.results ?? []
        return observations.compactMap { observation in
            guard let recognizedPoints = try? observation.recognizedPoints(.all) else {
                return nil
            }
            var mapped: [VNHumanBodyPoseObservation.JointName: PoseJoint] = [:]
            for (jointName, point) in recognizedPoints where point.confidence > 0 {
                let uikitPoint = Geometry.clampedNormalized(Geometry.visionPointToUIKit(point.location))
                mapped[jointName] = PoseJoint(point: uikitPoint, confidence: point.confidence)
            }
            return mapped.isEmpty ? nil : Pose(joints: mapped)
        }
    }
}
