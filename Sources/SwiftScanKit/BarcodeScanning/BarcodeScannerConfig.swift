import Foundation

/// Configuration for barcode scanning sessions and still-image barcode detection.
public struct BarcodeScannerConfig: Sendable, Equatable {
    /// Symbologies to detect.
    public var symbologies: [Symbology]
    /// Preferred camera lens position for live scanning.
    public var cameraPosition: CameraPosition
    /// Enables haptic feedback in `BarcodeScannerView` when a barcode is detected.
    public var enablesHaptics: Bool
    /// Shows the torch toggle button in `BarcodeScannerView`.
    public var showsTorchButton: Bool
    /// Shows a framing reticle overlay in `BarcodeScannerView`.
    public var showsScanOverlay: Bool
    /// Minimum delay in seconds before emitting the same payload consecutively in continuous mode.
    public var deduplicationInterval: TimeInterval

    public init(
        symbologies: [Symbology] = Symbology.common,
        cameraPosition: CameraPosition = .back,
        enablesHaptics: Bool = true,
        showsTorchButton: Bool = true,
        showsScanOverlay: Bool = true,
        deduplicationInterval: TimeInterval = 1.5
    ) {
        self.symbologies = symbologies
        self.cameraPosition = cameraPosition
        self.enablesHaptics = enablesHaptics
        self.showsTorchButton = showsTorchButton
        self.showsScanOverlay = showsScanOverlay
        self.deduplicationInterval = deduplicationInterval
    }
}
