import PhotosUI
import SwiftUI
import SwiftScanKit

struct TextRecognitionDemoScreen: View {
    @State private var selectedItem: PhotosPickerItem?
    @State private var recognized: RecognizedText?
    @State private var showLiveOCR = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                PhotosPicker("Pick Photo for OCR", selection: $selectedItem, matching: .images)
                Button("Open Live Camera OCR") {
                    showLiveOCR = true
                }
            }

            if let errorMessage {
                Section("Error") {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }

            if let recognized {
                Section("Recognized Text (\(recognized.blocks.count) blocks)") {
                    Text(recognized.text)
                        .font(.body)
                        .textSelection(.enabled)
                }
            }
        }
        .navigationTitle("Text Recognition")
        .onChange(of: selectedItem) { newItem in
            Task {
                guard let data = try? await newItem?.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else { return }
                do {
                    recognized = try await TextRecognizer.recognize(in: image, languages: [.english, .hindi])
                    errorMessage = nil
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
        .sheet(isPresented: $showLiveOCR) {
            NavigationStack {
                LiveTextView(languages: [.english]) { result in
                    recognized = result
                }
                .navigationTitle("Live OCR")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { showLiveOCR = false }
                    }
                }
            }
        }
    }
}
