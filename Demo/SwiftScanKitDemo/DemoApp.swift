import SwiftUI
import SwiftScanKit

@main
struct SwiftScanKitDemoApp: App {
    var body: some Scene {
        WindowGroup {
            DemoHomeView()
        }
    }
}

struct DemoHomeView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Capture & Live") {
                    NavigationLink("Document Scanner", destination: DocumentScannerDemoScreen())
                    NavigationLink("Barcode & QR Scanner", destination: BarcodeDemoScreen())
                    NavigationLink("Text Recognition (OCR)", destination: TextRecognitionDemoScreen())
                    NavigationLink("Camera Core & Permissions", destination: CameraCoreDemoScreen())
                }
                Section("Vision Analysis") {
                    NavigationLink("Face & Landmarks", destination: FaceDemoScreen())
                    NavigationLink("Body Pose Skeleton", destination: BodyPoseDemoScreen())
                }
                Section("Card Parsers") {
                    NavigationLink("Business Card Parser", destination: BusinessCardDemoScreen())
                    NavigationLink("ID Card Parser (AAMVA & Visual)", destination: IDCardDemoScreen())
                }
            }
            .navigationTitle("SwiftScanKit Demo")
        }
    }
}
