import PhotosUI
import SwiftUI
import SwiftScanKit

struct FaceDemoScreen: View {
    @State private var selectedItem: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var faces: [Face] = []
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 16) {
            PhotosPicker("Select Portrait Photo", selection: $selectedItem, matching: .images)
                .buttonStyle(.borderedProminent)

            if let image {
                FaceOverlayView(image: image, faces: faces)
                    .frame(maxHeight: 380)
                Text("Detected \(faces.count) face(s)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "face.smiling")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                    Text("Pick a photo")
                        .font(.headline)
                    Text("Choose a photo to detect face boxes and landmarks.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.vertical, 32)
            }

            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red)
            }
            Spacer()
        }
        .padding()
        .navigationTitle("Face Detection")
        .onChange(of: selectedItem) { newItem in
            Task {
                guard let data = try? await newItem?.loadTransferable(type: Data.self),
                      let picked = UIImage(data: data) else { return }
                image = picked
                do {
                    faces = try await FaceDetector.detect(in: picked, config: FaceDetectorConfig(detectLandmarks: true, evaluateCaptureQuality: true))
                    errorMessage = nil
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}

struct BodyPoseDemoScreen: View {
    @State private var selectedItem: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var pose: Pose?
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 16) {
            PhotosPicker("Select Full-Body Photo", selection: $selectedItem, matching: .images)
                .buttonStyle(.borderedProminent)

            if let image {
                PoseOverlayView(image: image, pose: pose)
                    .frame(maxHeight: 380)
                if let wrist = pose?.joint(.leftWrist) {
                    Text(String(format: "Left wrist: (%.2f, %.2f)", wrist.x, wrist.y))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "figure.walk")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                    Text("Pick a photo")
                        .font(.headline)
                    Text("Choose a photo to overlay 19-point body pose joints.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.vertical, 32)
            }

            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red)
            }
            Spacer()
        }
        .padding()
        .navigationTitle("Body Pose")
        .onChange(of: selectedItem) { newItem in
            Task {
                guard let data = try? await newItem?.loadTransferable(type: Data.self),
                      let picked = UIImage(data: data) else { return }
                image = picked
                do {
                    pose = try await BodyPoseDetector.detect(in: picked)
                    errorMessage = nil
                } catch {
                    pose = nil
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}
