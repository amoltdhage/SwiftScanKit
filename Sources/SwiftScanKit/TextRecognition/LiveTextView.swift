import SwiftUI
import UIKit

/// SwiftUI live camera OCR view with throttled frame recognition and bounding-box highlights.
@MainActor
public struct LiveTextView: View {
    private let config: TextRecognizerConfig
    private let recognitionInterval: TimeInterval
    private let onRecognized: (RecognizedText) -> Void

    @State private var session: CameraSession
    @State private var latestResult: RecognizedText?
    @State private var isPaused = false
    @State private var isTorchOn = false
    @State private var hasTorch = false
    @State private var errorState: SwiftScanError?

    public init(
        languages: [ScanLanguage] = [.english],
        recognitionInterval: TimeInterval = 0.45,
        onRecognized: @escaping (RecognizedText) -> Void
    ) {
        let ocrConfig = TextRecognizerConfig(
            recognitionLevel: .fast,
            languages: languages,
            usesLanguageCorrection: true
        )
        self.config = ocrConfig
        self.recognitionInterval = recognitionInterval
        self.onRecognized = onRecognized
        self._session = State(initialValue: CameraSession(
            config: CameraSessionConfig(
                position: .back,
                preset: .high,
                emitsVideoFrames: true,
                maxFrameRate: 10
            )
        ))
    }

    public init(
        config: TextRecognizerConfig,
        recognitionInterval: TimeInterval = 0.45,
        onRecognized: @escaping (RecognizedText) -> Void
    ) {
        self.config = config
        self.recognitionInterval = recognitionInterval
        self.onRecognized = onRecognized
        self._session = State(initialValue: CameraSession(
            config: CameraSessionConfig(
                position: .back,
                preset: .high,
                emitsVideoFrames: true,
                maxFrameRate: 10
            )
        ))
    }

    public var body: some View {
        ZStack {
            if let errorState {
                errorFallbackView(errorState)
            } else {
                CameraPreview(session: session)
                    .ignoresSafeArea()
                    .accessibilityLabel("Live OCR camera preview")

                if let latestResult {
                    textHighlightsOverlay(latestResult)
                }

                controlsOverlay
            }
        }
        .background(Color.black)
        .task {
            await runLiveOCR()
        }
        .onDisappear {
            Task {
                _ = try? await session.setTorch(false)
                await session.stop()
            }
        }
    }

    private func textHighlightsOverlay(_ recognized: RecognizedText) -> some View {
        GeometryReader { proxy in
            ForEach(recognized.lines) { line in
                let rect = Geometry.denormalize(line.boundingBox, in: proxy.size)
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.yellow.opacity(0.9), lineWidth: 1.5)
                    .background(Color.yellow.opacity(0.12))
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var controlsOverlay: some View {
        VStack {
            HStack {
                Button {
                    isPaused.toggle()
                } label: {
                    Label {
                        Text(isPaused ? "Resume" : "Pause", bundle: .module)
                    } icon: {
                        Image(systemName: isPaused ? "play.fill" : "pause.fill")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                }
                .accessibilityLabel(isPaused ? "Resume live text recognition" : "Pause live text recognition")

                Spacer()

                if hasTorch {
                    Button {
                        toggleTorch()
                    } label: {
                        Image(systemName: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(isTorchOn ? .yellow : .white)
                            .padding(12)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel(isTorchOn ? "Turn off flashlight" : "Turn on flashlight")
                }
            }
            .padding()

            Spacer()

            if let previewText = latestResult?.text, !previewText.isEmpty {
                Text(previewText)
                    .font(.caption)
                    .lineLimit(3)
                    .foregroundStyle(.white)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .padding()
                    .accessibilityLabel("Recognized text: \(previewText)")
            }
        }
    }

    private func errorFallbackView(_ error: SwiftScanError) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "text.viewfinder")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("Live Text Unavailable", bundle: .module)
                .font(.headline)
            Text(error.localizedDescription)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if case .permissionDenied = error {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text("Open Settings", bundle: .module)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }

    private func runLiveOCR() async {
        do {
            try await session.start()
            hasTorch = await session.hasTorch
            let stream = await session.frames()
            var throttle = FrameThrottle(interval: recognitionInterval)

            for await frame in stream {
                if Task.isCancelled { break }
                if isPaused { continue }

                guard throttle.shouldProcess() else {
                    continue
                }

                if let recognized = try? await TextRecognizer.recognize(in: frame, config: config) {
                    latestResult = recognized
                    onRecognized(recognized)
                }
            }
        } catch let scanError as SwiftScanError {
            errorState = scanError
        } catch {
            errorState = .cameraUnavailable(reason: error.localizedDescription)
        }
    }

    private func toggleTorch() {
        let target = !isTorchOn
        Task {
            if let active = try? await session.setTorch(target) {
                isTorchOn = active ? target : false
            }
        }
    }
}
