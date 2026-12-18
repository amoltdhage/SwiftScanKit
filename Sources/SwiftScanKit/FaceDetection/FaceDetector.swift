import UIKit
@preconcurrency import Vision

/// On-device face rectangle, head pose angle, capture quality, and landmark detector.
public enum FaceDetector {

    /// Detects faces in `image` with landmarks enabled by default.
    public static func detect(
        in image: UIImage,
        config: FaceDetectorConfig = FaceDetectorConfig()
    ) async throws -> [Face] {
        guard let cgImage = image.cgImage else {
            throw SwiftScanError.lowQualityImage(reason: "Image has no backing CGImage bitmap.")
        }
        let orientation = Geometry.cgImageOrientation(from: image.imageOrientation)

        return try await Task.detached(priority: .userInitiated) {
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            return try performDetection(handler: handler, config: config)
        }.value
    }

    /// Detects faces in a live `CameraFrame`.
    public static func detect(
        in frame: CameraFrame,
        config: FaceDetectorConfig = FaceDetectorConfig(detectLandmarks: false)
    ) async throws -> [Face] {
        return try await Task.detached(priority: .userInitiated) {
            let handler = VNImageRequestHandler(
                cvPixelBuffer: frame.pixelBuffer,
                orientation: frame.orientation,
                options: [:]
            )
            return try performDetection(handler: handler, config: config)
        }.value
    }

    // MARK: - Vision Execution

    private static func performDetection(
        handler: VNImageRequestHandler,
        config: FaceDetectorConfig
    ) throws -> [Face] {
        var requests: [VNImageBasedRequest] = []

        let landmarksRequest: VNDetectFaceLandmarksRequest?
        let rectanglesRequest: VNDetectFaceRectanglesRequest?

        if config.detectLandmarks {
            let req = VNDetectFaceLandmarksRequest()
            landmarksRequest = req
            rectanglesRequest = nil
            requests.append(req)
        } else {
            let req = VNDetectFaceRectanglesRequest()
            rectanglesRequest = req
            landmarksRequest = nil
            requests.append(req)
        }

        let qualityRequest: VNDetectFaceCaptureQualityRequest?
        if config.evaluateCaptureQuality {
            let req = VNDetectFaceCaptureQualityRequest()
            qualityRequest = req
            requests.append(req)
        } else {
            qualityRequest = nil
        }

        do {
            try handler.perform(requests)
        } catch {
            throw SwiftScanError.parsingFailed(feature: "FaceDetector", reason: error.localizedDescription)
        }

        let observations: [VNFaceObservation] = if let landmarksRequest {
            landmarksRequest.results ?? []
        } else {
            rectanglesRequest?.results ?? []
        }

        let qualityResults = qualityRequest?.results ?? []

        return observations.enumerated().map { index, obs in
            let visionBox = obs.boundingBox
            let uikitBox = Geometry.clampedNormalized(Geometry.visionRectToUIKit(visionBox))
            let landmarks = obs.landmarks.map { mapLandmarks($0, faceVisionBox: visionBox) }
            let quality = index < qualityResults.count ? qualityResults[index].faceCaptureQuality : obs.faceCaptureQuality

            return Face(
                boundingBox: uikitBox,
                confidence: obs.confidence,
                roll: obs.roll?.doubleValue,
                yaw: obs.yaw?.doubleValue,
                pitch: obs.pitch?.doubleValue,
                captureQuality: quality,
                landmarks: landmarks
            )
        }
    }

    private static func mapLandmarks(
        _ raw: VNFaceLandmarks2D,
        faceVisionBox: CGRect
    ) -> FaceLandmarks {
        func project(_ region: VNFaceLandmarkRegion2D?) -> [CGPoint] {
            guard let region else { return [] }
            return region.normalizedPoints.map { pt in
                let visionImagePoint = CGPoint(
                    x: faceVisionBox.minX + pt.x * faceVisionBox.width,
                    y: faceVisionBox.minY + pt.y * faceVisionBox.height
                )
                return Geometry.clampedNormalized(Geometry.visionPointToUIKit(visionImagePoint))
            }
        }

        return FaceLandmarks(
            leftEye: project(raw.leftEye),
            rightEye: project(raw.rightEye),
            leftEyebrow: project(raw.leftEyebrow),
            rightEyebrow: project(raw.rightEyebrow),
            nose: project(raw.nose),
            noseCrest: project(raw.noseCrest),
            outerLips: project(raw.outerLips),
            innerLips: project(raw.innerLips),
            faceContour: project(raw.faceContour),
            leftPupil: project(raw.leftPupil),
            rightPupil: project(raw.rightPupil)
        )
    }
}
