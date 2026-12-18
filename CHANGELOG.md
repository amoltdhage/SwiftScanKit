# Changelog

All notable changes to SwiftScanKit will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-19

### Added
- **Camera Core**: `CameraSession` actor, `CameraFrame`, `CameraPreview`, `PermissionManager`, `OrientationCoordinator`, and `SwiftScanError`.
- **Document Scanner**: `DocumentScannerView` and `DocumentScanner.scan(maxPages:quality:autoRecognizeText:)` wrapping VisionKit with `ScannedPage` results.
- **Text Recognition (OCR)**: `TextRecognizer` with hierarchical `RecognizedText` (`document` > `block` > `line` > `word`), configurable languages and recognition levels, and `LiveTextView` for throttled live camera OCR.
- **Barcode & QR Scanner**: `BarcodeScanner` (`AsyncStream`, single-shot async, and still-image Vision scanning), `BarcodeScannerView` with scan overlay, torch toggle, and haptic feedback, plus `Symbology` mapping.
- **Face Detection**: `FaceDetector` (rectangles, roll/yaw/pitch, capture quality, and facial landmarks) with `FaceOverlayView`.
- **Body Pose Detection**: `BodyPoseDetector` (19 recognized joints with confidence scores) and `PoseOverlayView` skeleton renderer.
- **Business Card Parser**: `BusinessCardParser` with multi-pass email, phone, URL, address, company, title, and name heuristics, per-field confidence scores, and `CNContact` export.
- **ID Card Parser**: Full `AAMVAParser` for US/Canadian driver's license PDF417 barcodes, `VisualIDParser` with extensible `IDProfile` registry (`USLicenseProfile`, `IndiaIDProfile`, `GenericProfile`), and `redacted()` masking.
- **Privacy & Docs**: `PrivacyInfo.xcprivacy` manifest, DocC catalog, AAMVA technical notes, and standalone SwiftUI demo app.
