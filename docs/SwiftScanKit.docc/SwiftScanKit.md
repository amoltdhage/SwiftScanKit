# ``SwiftScanKit``

A modern, async/await-first, zero-dependency scanning toolkit for iOS built on VisionKit, Vision, AVFoundation, SwiftUI, and Contacts.

## Overview

SwiftScanKit provides a unified SwiftUI and `async`/`await` API across eight on-device capabilities:

- **Document Scanning**: ``DocumentScanner`` and ``DocumentScannerView``
- **Text Recognition (OCR)**: ``TextRecognizer``, ``RecognizedText``, and ``LiveTextView``
- **Barcode & QR Scanning**: ``BarcodeScanner``, ``BarcodeScannerView``, and ``Symbology``
- **Face Detection & Landmarks**: ``FaceDetector``, ``Face``, and ``FaceOverlayView``
- **Body Pose Detection**: ``BodyPoseDetector``, ``Pose``, and ``PoseOverlayView``
- **Business Card Parser**: ``BusinessCardParser``, ``BusinessCard``, and ``ContactExporter``
- **ID Card Parser**: ``IDCardParser``, ``AAMVAParser``, ``VisualIDParser``, and ``IDCard``
- **Camera Core**: ``CameraSession``, ``CameraFrame``, ``CameraPreview``, ``PermissionManager``, and ``OrientationCoordinator``

All processing runs strictly on-device with zero network calls and zero third-party dependencies.

## Coordinate Space

Vision APIs return normalized coordinates with a bottom-left origin. SwiftScanKit converts every public bounding box and point to **normalized `[0, 1]` top-left origin** coordinates via ``Geometry`` so results map directly onto UIKit and SwiftUI views.
