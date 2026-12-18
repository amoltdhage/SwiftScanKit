import SwiftUI
import UIKit
import Vision

/// Renders an image with an aspect-correct 2D human body skeleton overlay.
@MainActor
public struct PoseOverlayView: View {
    public let image: UIImage
    public let poses: [Pose]
    public var minimumConfidence: Float
    public var boneColor: Color
    public var jointColor: Color

    /// Convenience initializer matching `PoseOverlayView(image: image, pose: pose)`.
    public init(
        image: UIImage,
        pose: Pose?,
        minimumConfidence: Float = 0.2,
        boneColor: Color = .orange,
        jointColor: Color = .white
    ) {
        self.image = image
        self.poses = pose.map { [$0] } ?? []
        self.minimumConfidence = minimumConfidence
        self.boneColor = boneColor
        self.jointColor = jointColor
    }

    public init(
        image: UIImage,
        poses: [Pose],
        minimumConfidence: Float = 0.2,
        boneColor: Color = .orange,
        jointColor: Color = .white
    ) {
        self.image = image
        self.poses = poses
        self.minimumConfidence = minimumConfidence
        self.boneColor = boneColor
        self.jointColor = jointColor
    }

    public var body: some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .overlay {
                GeometryReader { proxy in
                    let imageSize = image.size
                    Canvas { context, size in
                        for pose in poses {
                            for (startName, endName) in Pose.skeletonConnections {
                                guard let startNorm = pose.joint(startName, minimumConfidence: minimumConfidence),
                                      let endNorm = pose.joint(endName, minimumConfidence: minimumConfidence) else {
                                    continue
                                }
                                let p1 = Geometry.projectNormalizedPoint(
                                    startNorm,
                                    imageSize: imageSize,
                                    in: size,
                                    contentMode: .aspectFit
                                )
                                let p2 = Geometry.projectNormalizedPoint(
                                    endNorm,
                                    imageSize: imageSize,
                                    in: size,
                                    contentMode: .aspectFit
                                )
                                var bone = Path()
                                bone.move(to: p1)
                                bone.addLine(to: p2)
                                context.stroke(bone, with: .color(boneColor), lineWidth: 3)
                            }

                            for (_, joint) in pose.joints where joint.confidence >= minimumConfidence {
                                let pt = Geometry.projectNormalizedPoint(
                                    joint.point,
                                    imageSize: imageSize,
                                    in: size,
                                    contentMode: .aspectFit
                                )
                                let circle = Path(ellipseIn: CGRect(
                                    x: pt.x - 4,
                                    y: pt.y - 4,
                                    width: 8,
                                    height: 8
                                ))
                                context.fill(circle, with: .color(jointColor))
                                context.stroke(circle, with: .color(boneColor), lineWidth: 1.5)
                            }
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Image with \(poses.count) detected body pose\(poses.count == 1 ? "" : "s")")
    }
}
