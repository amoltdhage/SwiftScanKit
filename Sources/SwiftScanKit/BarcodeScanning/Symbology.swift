import AVFoundation
import Foundation
import Vision

/// Supported barcode and 2D matrix symbologies across live camera and still-image detection.
public enum Symbology: String, Sendable, Equatable, Hashable, CaseIterable {
    case qr
    case ean8
    case ean13
    case upce
    case code39
    case code93
    case code128
    case pdf417
    case aztec
    case dataMatrix
    case itf14
    case interleaved2of5
    case codabar

    /// All symbologies supported by SwiftScanKit.
    public static let all: [Symbology] = Symbology.allCases

    /// Common retail and document symbologies (QR, EAN, UPC, Code128, PDF417).
    public static let common: [Symbology] = [.qr, .ean13, .ean8, .upce, .code128, .pdf417]

    /// Corresponding `AVMetadataObject.ObjectType` for live camera scanning.
    public var avMetadataObjectType: AVMetadataObject.ObjectType {
        switch self {
        case .qr: return .qr
        case .ean8: return .ean8
        case .ean13: return .ean13
        case .upce: return .upce
        case .code39: return .code39
        case .code93: return .code93
        case .code128: return .code128
        case .pdf417: return .pdf417
        case .aztec: return .aztec
        case .dataMatrix: return .dataMatrix
        case .itf14: return .itf14
        case .interleaved2of5: return .interleaved2of5
        case .codabar: return .codabar
        }
    }

    /// Corresponding `VNBarcodeSymbology` for still-image Vision detection.
    public var vnBarcodeSymbology: VNBarcodeSymbology {
        switch self {
        case .qr: return .qr
        case .ean8: return .ean8
        case .ean13: return .ean13
        case .upce: return .upce
        case .code39: return .code39
        case .code93: return .code93
        case .code128: return .code128
        case .pdf417: return .pdf417
        case .aztec: return .aztec
        case .dataMatrix: return .dataMatrix
        case .itf14: return .itf14
        case .interleaved2of5: return .i2of5
        case .codabar: return .codabar
        }
    }

    /// Maps an `AVMetadataObject.ObjectType` back to a `Symbology` if supported.
    public init?(avMetadataObjectType: AVMetadataObject.ObjectType) {
        switch avMetadataObjectType {
        case .qr: self = .qr
        case .ean8: self = .ean8
        case .ean13: self = .ean13
        case .upce: self = .upce
        case .code39, .code39Mod43: self = .code39
        case .code93: self = .code93
        case .code128: self = .code128
        case .pdf417: self = .pdf417
        case .aztec: self = .aztec
        case .dataMatrix: self = .dataMatrix
        case .itf14: self = .itf14
        case .interleaved2of5: self = .interleaved2of5
        case .codabar: self = .codabar
        default: return nil
        }
    }

    /// Maps a `VNBarcodeSymbology` back to a `Symbology` if supported.
    public init?(vnSymbology: VNBarcodeSymbology) {
        switch vnSymbology {
        case .qr: self = .qr
        case .ean8: self = .ean8
        case .ean13: self = .ean13
        case .upce: self = .upce
        case .code39, .code39Checksum, .code39FullASCII, .code39FullASCIIChecksum: self = .code39
        case .code93, .code93i: self = .code93
        case .code128: self = .code128
        case .pdf417, .microPDF417: self = .pdf417
        case .aztec: self = .aztec
        case .dataMatrix: self = .dataMatrix
        case .itf14: self = .itf14
        case .i2of5, .i2of5Checksum: self = .interleaved2of5
        case .codabar: self = .codabar
        default: return nil
        }
    }
}
