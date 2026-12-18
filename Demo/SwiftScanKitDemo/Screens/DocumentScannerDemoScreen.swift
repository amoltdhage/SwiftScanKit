import SwiftUI
import SwiftScanKit

struct DocumentScannerDemoScreen: View {
    @State private var pages: [ScannedPage] = []
    @State private var showScanner = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                Button("Scan Document (SwiftUI)") {
                    showScanner = true
                }
                Button("Scan Document (Async API)") {
                    Task {
                        do {
                            pages = try await DocumentScanner.scan(maxPages: 5, quality: .full, autoRecognizeText: true)
                            errorMessage = nil
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                }
            }

            if let errorMessage {
                Section("Status") {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }

            Section("Scanned Pages (\(pages.count))") {
                ForEach(pages) { page in
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Page \(page.index + 1)").font(.headline)
                        Image(uiImage: page.croppedImage ?? page.image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        if let text = page.text {
                            Text(text)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Document Scanner")
        .sheet(isPresented: $showScanner) {
            DocumentScannerView(maxPages: 5, quality: .full, autoRecognizeText: true) { result in
                switch result {
                case .success(let scanned):
                    pages = scanned
                    errorMessage = nil
                case .failure(let error):
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}
