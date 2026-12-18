import SwiftUI
import UIKit

/// Renders an image alongside aspect-correct face bounding boxes and optional facial landmark points.
@MainActor
public struct FaceOverlayView: View {
    public let image: UIImage
    public let faces: [Face]
    public var showsLandmarks: Bool
    public var boundingBoxColor: Color
    public var landmarkColor: Color

    public init(
        image: UIImage,
        faces: [Face],
        showsLandmarks: Bool = true,
        boundingBoxColor: Color = .green,
        landmarkColor: Color = .cyan
    ) {
        self.image = image
        self.faces = faces
        self.showsLandmarks = showsLandmarks
        self.boundingBoxColor = boundingBoxColor
        self.landmarkColor = landmarkColor
    }

    public var body: some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .overlay {
                GeometryReader { proxy in
                    let imageSize = image.size
                    Canvas { context, size in
                        for face in faces {
                            let projectedBox = Geometry.projectNormalizedRect(
                                face.boundingBox,
                                imageSize: imageSize,
                                in: size,
                                contentMode: .aspectFit
                            )
                            let boxPath = Path(roundedRect: projectedBox, cornerRadius: 6)
                            context.stroke(boxPath, with: .color(boundingBoxColor), lineWidth: 2)

                            if showsLandmarks, let landmarks = face.landmarks {
                                for region in landmarks.allRegions {
                                    for point in region {
                                        let projected = Geometry.projectNormalizedPoint(
                                            point,
                                            imageSize: imageSize,
                                            in: size,
                                            contentMode: .aspectFit
                                        )
                                        let dot = Path(ellipseIn: CGRect(
                                            x: projected.x - 2,
                                            y: projected.y - 2,
                                            width: 4,
                                            height: 4
                                        ))
                                        context.fill(dot, with: .color(landmarkColor))
                                    }
                                }
                            }
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Image with \(faces.count) detected face\(faces.count == 1 ? "" : "s")")
    }
}
