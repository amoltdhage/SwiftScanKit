import SwiftUI
import SwiftScanKit

struct BarcodeDemoScreen: View {
    @State private var detectedCodes: [Barcode] = []
    @State private var showLiveScanner = false

    var body: some View {
        List {
            Section {
                Button("Open Live Barcode Scanner") {
                    showLiveScanner = true
                }
            }
            Section("Detected Barcodes") {
                if detectedCodes.isEmpty {
                    Text("No barcodes scanned yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(detectedCodes) { code in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(code.symbology.rawValue.uppercased())
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            Text(code.payloadString ?? "<binary payload>")
                                .font(.body.monospaced())
                        }
                    }
                }
            }
        }
        .navigationTitle("Barcode Scanner")
        .sheet(isPresented: $showLiveScanner) {
            NavigationStack {
                BarcodeScannerView(symbologies: [.qr, .ean13, .code128, .pdf417]) { code in
                    detectedCodes.insert(code, at: 0)
                }
                .navigationTitle("Scan Code")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { showLiveScanner = false }
                    }
                }
            }
        }
    }
}
