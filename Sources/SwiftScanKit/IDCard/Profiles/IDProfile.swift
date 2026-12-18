import Foundation

/// Protocol implemented by country- or region-specific visual OCR ID card parsers.
///
/// Register or pass custom profiles directly to ``IDCardParser/parse(image:profile:languages:)``
/// or ``IDCardParser/parse(text:profile:)``.
public protocol IDProfile: Sendable {
    /// Human-readable identifier for error diagnostics (e.g., `"USLicenseProfile"`).
    var name: String { get }
    /// ISO 3166-1 alpha-3 country code associated with this profile (e.g., `"USA"`, `"IND"`).
    var countryCode: String? { get }

    /// Parses recognized OCR text lines into an `IDCard` or throws `SwiftScanError.parsingFailed`.
    func parse(recognizedText: RecognizedText) throws -> IDCard
}

/// Built-in selector for regional visual ID card profiles.
public enum IDCardProfile: Sendable {
    /// United States & Canadian driver's licenses and state IDs.
    case us
    /// Indian identity documents (PAN card, Aadhaar card, Driving Licence).
    case india
    /// Generic labeled IDs and Passport/ID MRZ lines.
    case generic
    /// Custom user-supplied `IDProfile` implementation.
    case custom(any IDProfile)

    /// Resolves the concrete `IDProfile` implementation.
    public var profile: any IDProfile {
        switch self {
        case .us: return USLicenseProfile()
        case .india: return IndiaIDProfile()
        case .generic: return GenericProfile()
        case .custom(let customProfile): return customProfile
        }
    }
}
