import Contacts
import Foundation

/// Per-field confidence scores (`0...1`) for a parsed `BusinessCard`.
public struct BusinessCardConfidence: Sendable, Equatable {
    public let name: Float
    public let title: Float
    public let company: Float
    public let emails: Float
    public let phones: Float
    public let websites: Float
    public let address: Float

    /// Overall mean confidence across populated fields.
    public var overall: Float {
        let values = [name, title, company, emails, phones, websites, address].filter { $0 > 0 }
        guard !values.isEmpty else { return 0 }
        return values.reduce(0, +) / Float(values.count)
    }

    public init(
        name: Float = 0,
        title: Float = 0,
        company: Float = 0,
        emails: Float = 0,
        phones: Float = 0,
        websites: Float = 0,
        address: Float = 0
    ) {
        self.name = name
        self.title = title
        self.company = company
        self.emails = emails
        self.phones = phones
        self.websites = websites
        self.address = address
    }
}

/// Structured contact information extracted from a business card image or OCR text.
public struct BusinessCard: Sendable, Equatable {
    /// Person's full name, if detected.
    public let name: String?
    /// Job title or role (e.g., `"Senior iOS Engineer"`), if detected.
    public let title: String?
    /// Organization or company name, if detected.
    public let company: String?
    /// Extracted phone numbers in display order.
    public let phones: [String]
    /// Extracted email addresses in lowercase.
    public let emails: [String]
    /// Extracted website URL strings.
    public let websites: [String]
    /// Extracted mailing/office address, if detected.
    public let address: String?
    /// Full raw OCR text used during parsing.
    public let rawText: String
    /// Per-field extraction confidence scores.
    public let confidence: BusinessCardConfidence

    /// Parsed `URL` objects for each entry in `websites`.
    public var websiteURLs: [URL] {
        websites.compactMap { raw in
            if raw.lowercased().hasPrefix("http://") || raw.lowercased().hasPrefix("https://") {
                return URL(string: raw)
            }
            return URL(string: "https://\(raw)")
        }
    }

    public init(
        name: String? = nil,
        title: String? = nil,
        company: String? = nil,
        phones: [String] = [],
        emails: [String] = [],
        websites: [String] = [],
        address: String? = nil,
        rawText: String,
        confidence: BusinessCardConfidence = BusinessCardConfidence()
    ) {
        self.name = name
        self.title = title
        self.company = company
        self.phones = phones
        self.emails = emails
        self.websites = websites
        self.address = address
        self.rawText = rawText
        self.confidence = confidence
    }

    /// Converts this parsed card into a `CNMutableContact` ready for Apple Contacts saving or editing.
    public func toCNContact() -> CNMutableContact {
        ContactExporter.makeContact(from: self)
    }
}
