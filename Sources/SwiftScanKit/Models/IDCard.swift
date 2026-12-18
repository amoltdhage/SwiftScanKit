import Foundation

/// Document category inferred from AAMVA barcode headers or visual ID profiles.
public enum IDDocumentType: String, Sendable, Equatable, Hashable {
    case driversLicense
    case stateID
    case nationalID
    case passport
    case taxID
    case unknown
}

/// Source pipeline that produced an `IDCard`.
public enum IDParsingSource: String, Sendable, Equatable, Hashable {
    /// Parsed directly from an AAMVA PDF417 barcode payload.
    case aamvaBarcode
    /// Parsed via on-device OCR + country profile heuristics.
    case visualOCR
}

/// Structured postal address parsed from an ID document.
public struct IDAddress: Sendable, Equatable, Hashable {
    public let street: String?
    public let city: String?
    public let state: String?
    public let postalCode: String?
    public let country: String?

    /// Single-line display summary of populated address components.
    public var formatted: String {
        [street, city, [state, postalCode].compactMap { $0 }.joined(separator: " "), country]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    public init(
        street: String? = nil,
        city: String? = nil,
        state: String? = nil,
        postalCode: String? = nil,
        country: String? = nil
    ) {
        self.street = street
        self.city = city
        self.state = state
        self.postalCode = postalCode
        self.country = country
    }
}

/// Structured identity document parsed from an AAMVA PDF417 barcode or visual OCR profile.
public struct IDCard: Sendable, Equatable {
    public let documentType: IDDocumentType
    public let source: IDParsingSource
    public let countryCode: String?

    public let fullName: String?
    public let firstName: String?
    public let middleName: String?
    public let lastName: String?

    public let dateOfBirth: Date?
    public let dateOfBirthString: String?
    public let issueDate: Date?
    public let issueDateString: String?
    public let expiryDate: Date?
    public let expiryDateString: String?

    public let documentNumber: String?
    public let issuingAuthority: String?
    public let address: IDAddress?

    public let sex: String?
    public let eyeColor: String?
    public let hairColor: String?
    public let height: String?
    public let weight: String?
    public let vehicleClass: String?
    public let restrictions: String?
    public let endorsements: String?

    /// Parsing confidence in `[0, 1]`. Valid AAMVA payloads report `1.0`.
    public let confidence: Float
    /// Additional raw AAMVA element codes (e.g. `"DCA"`, `"DCK"`) or extra visual fields.
    public let additionalFields: [String: String]
    /// Original barcode payload or raw OCR text.
    public let rawPayload: String

    public init(
        documentType: IDDocumentType = .unknown,
        source: IDParsingSource,
        countryCode: String? = nil,
        fullName: String? = nil,
        firstName: String? = nil,
        middleName: String? = nil,
        lastName: String? = nil,
        dateOfBirth: Date? = nil,
        dateOfBirthString: String? = nil,
        issueDate: Date? = nil,
        issueDateString: String? = nil,
        expiryDate: Date? = nil,
        expiryDateString: String? = nil,
        documentNumber: String? = nil,
        issuingAuthority: String? = nil,
        address: IDAddress? = nil,
        sex: String? = nil,
        eyeColor: String? = nil,
        hairColor: String? = nil,
        height: String? = nil,
        weight: String? = nil,
        vehicleClass: String? = nil,
        restrictions: String? = nil,
        endorsements: String? = nil,
        confidence: Float,
        additionalFields: [String: String] = [:],
        rawPayload: String
    ) {
        self.documentType = documentType
        self.source = source
        self.countryCode = countryCode
        self.fullName = fullName
        self.firstName = firstName
        self.middleName = middleName
        self.lastName = lastName
        self.dateOfBirth = dateOfBirth
        self.dateOfBirthString = dateOfBirthString
        self.issueDate = issueDate
        self.issueDateString = issueDateString
        self.expiryDate = expiryDate
        self.expiryDateString = expiryDateString
        self.documentNumber = documentNumber
        self.issuingAuthority = issuingAuthority
        self.address = address
        self.sex = sex
        self.eyeColor = eyeColor
        self.hairColor = hairColor
        self.height = height
        self.weight = weight
        self.vehicleClass = vehicleClass
        self.restrictions = restrictions
        self.endorsements = endorsements
        self.confidence = confidence
        self.additionalFields = additionalFields
        self.rawPayload = rawPayload
    }

    /// Returns a redacted copy with sensitive PII (document number, date of birth, street address,
    /// and raw payload) masked so logs or UI previews never expose raw credentials.
    public func redacted() -> IDCard {
        let maskedDocNumber = documentNumber.map { Self.maskPreservingSuffix($0, visibleCount: 4) }
        let maskedDOB = dateOfBirthString.map { _ in "••••-••-••" }
        let maskedAddress = address.map { addr in
            IDAddress(
                street: addr.street.map { _ in "•••• ••••••" },
                city: addr.city,
                state: addr.state,
                postalCode: addr.postalCode.map { Self.maskPreservingSuffix($0, visibleCount: 2) },
                country: addr.country
            )
        }

        let sensitiveKeys: Set<String> = [
            "DAQ", "DBB", "DAG", "DAH", "DAL", "DAM", "DCF", "DCK", "DDB", "AADHAAR", "PAN"
        ]
        var redactedFields = additionalFields
        for key in sensitiveKeys {
            if let existing = redactedFields[key] {
                redactedFields[key] = Self.maskPreservingSuffix(existing, visibleCount: 2)
            }
        }

        return IDCard(
            documentType: documentType,
            source: source,
            countryCode: countryCode,
            fullName: fullName,
            firstName: firstName,
            middleName: middleName,
            lastName: lastName,
            dateOfBirth: nil,
            dateOfBirthString: maskedDOB,
            issueDate: issueDate,
            issueDateString: issueDateString,
            expiryDate: expiryDate,
            expiryDateString: expiryDateString,
            documentNumber: maskedDocNumber,
            issuingAuthority: issuingAuthority,
            address: maskedAddress,
            sex: sex,
            eyeColor: eyeColor,
            hairColor: hairColor,
            height: height,
            weight: weight,
            vehicleClass: vehicleClass,
            restrictions: restrictions,
            endorsements: endorsements,
            confidence: confidence,
            additionalFields: redactedFields,
            rawPayload: "[REDACTED]"
        )
    }

    private static func maskPreservingSuffix(_ value: String, visibleCount: Int) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > visibleCount else {
            return String(repeating: "•", count: max(trimmed.count, 4))
        }
        let suffix = trimmed.suffix(visibleCount)
        let prefixCount = min(trimmed.count - visibleCount, 12)
        return String(repeating: "•", count: prefixCount) + suffix
    }
}
