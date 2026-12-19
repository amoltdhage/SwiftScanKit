# SwiftScanKit

[![CI](https://github.com/amoltdhage/SwiftScanKit/actions/workflows/ci.yml/badge.svg)](https://github.com/amoltdhage/SwiftScanKit/actions/workflows/ci.yml)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-orange.svg)
![iOS 16.0+](https://img.shields.io/badge/iOS-16.0%2B-blue.svg)
![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)

An async/await-first, SwiftUI-native scanning toolkit for iOS. Built entirely on Apple system frameworks (VisionKit, Vision, AVFoundation, SwiftUI, and Contacts) with zero third-party dependencies and zero network calls.

---

## Why SwiftScanKit

Apple gives iOS apps great scanning primitives, but wiring them up usually means repeating the same boilerplate across every project: `VNDocumentCameraViewController` delegates, `AVCaptureSession` lifecycle management, `CGImagePropertyOrientation` conversions, flipping Vision's bottom-left coordinates into UIKit's top-left space, and writing fragile regexes from scratch whenever you need to pull fields off a business card or ID.

SwiftScanKit puts all of that behind one import (`import SwiftScanKit`), typed `Sendable` models, SwiftUI views, and `async`/`await` functions.

## What's included

| Module | What it does | Entry points |
|---|---|---|
| **Document Scanner** | Multi-page capture with perspective crop and optional auto-OCR | `DocumentScannerView`, `DocumentScanner.scan(...)` |
| **Text Recognition (OCR)** | Hierarchical `document > block > line > word` OCR + live camera view | `TextRecognizer.recognize(...)`, `LiveTextView` |
| **Barcode & QR Scanner** | Single-shot async, continuous `AsyncStream`, SwiftUI camera view, and still images | `BarcodeScannerView`, `BarcodeScanner.scan(...)` |
| **Face Detection** | Bounding boxes, roll/yaw/pitch, capture quality, and facial landmarks | `FaceDetector.detect(...)`, `FaceOverlayView` |
| **Body Pose Detection** | 19 recognized 2D body joints and skeleton overlay | `BodyPoseDetector.detect(...)`, `PoseOverlayView` |
| **Business Card Parser** | Multi-pass email, phone, URL, address, company, title, and name extraction + `CNContact` export | `BusinessCardParser.parse(...)`, `card.toCNContact()` |
| **ID Card Parser** | Full AAMVA PDF417 barcode parser (US/CA licenses) + visual OCR country profiles + redaction | `IDCardParser.parse(aamva:)`, `IDCardParser.parse(image:profile:)`, `id.redacted()` |
| **Camera Core** | Actor-isolated `AVCaptureSession`, `AsyncStream<CameraFrame>`, permissions, and orientation sync | `CameraSession`, `CameraPreview`, `PermissionManager` |

---

## Requirements

- **iOS 16.0+**
- **Swift 5.9+**
- **Xcode 15+**

Add `NSCameraUsageDescription` (and `NSContactsUsageDescription` if you call `ContactExporter.saveToContacts`) to your app's `Info.plist`.

---

## Installation

### Swift Package Manager

Add SwiftScanKit in Xcode via **File > Add Package Dependencies...** or add it to `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/amoldhage/SwiftScanKit.git", from: "1.0.0")
]
```

Then import it where needed:

```swift
import SwiftScanKit
```

---

## Quick start

### 1. Document scanner

```swift
struct ScanSheetExample: View {
    @State private var pages: [ScannedPage] = []
    @State private var showScanner = false

    var body: some View {
        Button("Scan Document") { showScanner = true }
            .sheet(isPresented: $showScanner) {
                DocumentScannerView { result in
                    pages = (try? result.get()) ?? []
                }
            }
    }
}
```

Or call it imperatively from an async context:

```swift
let pages = try await DocumentScanner.scan(maxPages: 5, quality: .full)
```

### 2. Text recognition (OCR)

```swift
let result = try await TextRecognizer.recognize(in: image, languages: [.english, .hindi])
print(result.text)
let firstWordBox = result.blocks.first?.lines.first?.words.first?.boundingBox
```

Need low-latency recognition or custom settings?

```swift
var config = TextRecognizerConfig()
config.recognitionLevel = .accurate
config.usesLanguageCorrection = true
let ocr = try await TextRecognizer.recognize(in: image, config: config)
```

For live camera OCR, drop `LiveTextView` into your view hierarchy:

```swift
LiveTextView(languages: [.english]) { recognized in
    print(recognized.text)
}
```

### 3. QR & barcode scanner

```swift
// SwiftUI continuous scanner (includes reticle overlay, torch toggle, and haptics)
BarcodeScannerView(symbologies: [.qr, .code128]) { code in
    print("Scanned: \(code.payloadString ?? "")")
}
```

```swift
// Single-shot async scan
let barcode = try await BarcodeScanner.scan(types: [.qr, .pdf417])

// Still UIImage detection
let codes = try await BarcodeScanner.scan(in: image)
```

### 4. Face detection & landmarks

```swift
let faces = try await FaceDetector.detect(in: image)
if let face = faces.first {
    print(face.boundingBox, face.roll ?? 0, face.yaw ?? 0)
    print(face.landmarks?.leftEye ?? [])
}

FaceOverlayView(image: image, faces: faces)
```

### 5. Body pose detection

```swift
let pose = try await BodyPoseDetector.detect(in: image)
let wrist = pose.joint(.leftWrist)
let confidence = pose.confidence(.leftWrist)

PoseOverlayView(image: image, pose: pose)
```

### 6. Business card parser

```swift
let card = try await BusinessCardParser.parse(image: cardImage)
print(card.name ?? "", card.company ?? "", card.emails, card.phones)

let contact = card.toCNContact()
```

You can also run the parser directly on OCR text (`try BusinessCardParser.parse(text: rawText)`).

### 7. ID card parser

#### Route A — AAMVA PDF417 barcode (US & Canadian driver's licenses)

```swift
let barcode = try await BarcodeScanner.scan(types: [.pdf417])
let id = try IDCardParser.parse(aamva: barcode.payloadString ?? "")
print(id.fullName ?? "", id.documentNumber ?? "", id.expiryDateString ?? "")
```

#### Route B — Visual OCR fallback

```swift
let id = try await IDCardParser.parse(image: frontImage, profile: .india)
print(id.fullName ?? "", id.dateOfBirthString ?? "", id.documentNumber ?? "")

// Mask sensitive PII before logging or previewing
let masked = id.redacted()
```

Built-in profiles: `.us`, `.india` (PAN, Aadhaar, Indian Driving Licence), `.generic` (TD3 Passport MRZ + labeled fields), or `.custom(yourProfile)` conforming to `IDProfile`.

### 8. Error handling

Every throwing API surfaces `SwiftScanError`:

```swift
do {
    let barcode = try await BarcodeScanner.scan(types: [.qr])
    print(barcode.payloadString ?? "")
} catch let error as SwiftScanError {
    switch error {
    case .permissionDenied(let resource):
        print("Permission denied for \(resource.displayName)")
    case .noBarcodeFound, .noTextFound:
        print("Nothing detected in frame")
    case .parsingFailed(let feature, let reason):
        print("\(feature): \(reason)")
    case .cancelled:
        break
    default:
        print(error.localizedDescription)
    }
}
```

---

## Coordinate system

Vision returns normalized `[0, 1]` coordinates with a **bottom-left** origin. SwiftScanKit converts every public `boundingBox`, `bounds`, and landmark/joint `CGPoint` to **top-left normalized `[0, 1]` coordinates** via `Geometry` before returning them, so rectangles and points project directly onto SwiftUI and UIKit views without manual Y-flipping.

---

## Honest notes on parser accuracy

- **AAMVA PDF417 barcodes:** Parsing is deterministic against the AAMVA DL/ID standard (`versions 01–10+`). When a clean PDF417 string is scanned, structured fields are exact.
- **Business cards:** Email, phone, and URL extraction rely on pattern validation and consistently hit high precision across standard layouts. Name, job title, and company separation are heuristic-based—unusual typography, decorative taglines, or multi-column stylized cards can still swap a company name and person name. Every `BusinessCard` includes per-field `confidence` scores (`card.confidence`) so your UI can highlight uncertain fields for user confirmation before saving.
- **Visual ID OCR:** Glare, holograms, and low-contrast fonts vary widely across states and countries. Whenever visual profiles lack enough signals to identify a document reliably, they throw `SwiftScanError.parsingFailed` instead of guessing silently. Prefer Route A (PDF417 barcode) whenever an AAMVA barcode is available.

---

## Privacy

- **Zero network calls.** All image processing, OCR, barcode decoding, and card parsing run locally on-device.
- **Zero telemetry or analytics.**
- **Explicit permissions only.** SwiftScanKit never requests camera or Contacts permissions on package import or view creation—requests happen only when the user starts a scan or saves a contact.
- **Privacy manifest included.** Ships with [`PrivacyInfo.xcprivacy`](Sources/SwiftScanKit/PrivacyInfo.xcprivacy).

See [`docs/AAMVA_Notes.md`](docs/AAMVA_Notes.md) for the list of parsed AAMVA element codes and legal-use guidance.

---

## Demo app

Open [`Demo/SwiftScanKitDemo/SwiftScanKitDemo.xcodeproj`](Demo/SwiftScanKitDemo/SwiftScanKitDemo.xcodeproj) in Xcode, select a physical iPhone (for live camera features) or an iOS Simulator, and press `⌘R`. It includes standalone SwiftUI screens for every module, plus a pre-permission explainer pattern you can copy into your own onboarding flow.

---

## Comparison

| | SwiftScanKit | Raw Vision / AVFoundation | WeScan | DataScannerViewController |
|---|---|---|---|---|
| SwiftUI-first views + async/await | Yes | Manual delegates & queues | UIKit-era | iOS 16+ UIKit wrapper |
| Document + OCR + Barcode + Face + Pose | All in one | Separate APIs | Document only | Text & barcode only |
| Business card -> `CNContact` | Included | No | No | No |
| AAMVA & visual ID card parsing | Included | No | No | No |
| Zero third-party dependencies | Yes | Yes | Yes | Yes |
| Offline / zero telemetry | Yes | Yes | Yes | Yes |

---

## FAQ

**Does SwiftScanKit work in the iOS Simulator?**  
All still-image APIs (`TextRecognizer`, `BarcodeScanner.scan(in:)`, `FaceDetector`, `BodyPoseDetector`, `BusinessCardParser`, `IDCardParser`) and unit tests run in the iOS Simulator. Live camera modules (`CameraSession`, `BarcodeScannerView`, `LiveTextView`, `DocumentScannerView`) require a physical iOS device with a camera and return typed errors (`SwiftScanError.cameraUnavailable` or `.unsupportedFeature`) on simulator hardware.

**Why one target instead of separate targets per feature?**  
Because SwiftScanKit has zero third-party dependencies and compiles quickly as a single module, `import SwiftScanKit` keeps adoption simple. If compile times ever justify splitting modules in a future major release, it will be done cleanly under SemVer.

**Can I use `CameraSession` directly for custom Vision pipelines?**  
Yes. `CameraSession` is `public` and exposes `frames() -> AsyncStream<CameraFrame>`, `setTorch(_:)`, `switchCamera(to:)`, and `CameraPreview(session:)`.

---

## License

MIT License. See [LICENSE](LICENSE).
