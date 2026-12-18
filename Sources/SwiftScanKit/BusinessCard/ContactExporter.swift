import Contacts
import Foundation

/// Converts `BusinessCard` models into Apple Contacts (`CNMutableContact`) records.
public enum ContactExporter {

    /// Builds an unsaved `CNMutableContact` populated from all detected business card fields.
    public static func makeContact(from card: BusinessCard) -> CNMutableContact {
        let contact = CNMutableContact()

        if let fullName = card.name?.trimmingCharacters(in: .whitespacesAndNewlines), !fullName.isEmpty {
            let parts = splitName(fullName)
            contact.namePrefix = parts.prefix
            contact.givenName = parts.given
            contact.middleName = parts.middle
            contact.familyName = parts.family
            contact.nameSuffix = parts.suffix
        }

        if let company = card.company?.trimmingCharacters(in: .whitespacesAndNewlines), !company.isEmpty {
            contact.organizationName = company
        }

        if let title = card.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            contact.jobTitle = title
        }

        contact.emailAddresses = card.emails.enumerated().map { index, email in
            CNLabeledValue(
                label: index == 0 ? CNLabelWork : CNLabelOther,
                value: email as NSString
            )
        }

        contact.phoneNumbers = card.phones.enumerated().map { index, phone in
            let label = index == 0 ? CNLabelWork : CNLabelPhoneNumberMobile
            return CNLabeledValue(
                label: label,
                value: CNPhoneNumber(stringValue: phone)
            )
        }

        contact.urlAddresses = card.websites.map { site in
            let normalized = (site.lowercased().hasPrefix("http://") || site.lowercased().hasPrefix("https://"))
                ? site
                : "https://\(site)"
            return CNLabeledValue(label: CNLabelURLAddressHomePage, value: normalized as NSString)
        }

        if let address = card.address?.trimmingCharacters(in: .whitespacesAndNewlines), !address.isEmpty {
            let postal = CNMutablePostalAddress()
            postal.street = address
            contact.postalAddresses = [
                CNLabeledValue(label: CNLabelWork, value: postal)
            ]
        }

        return contact
    }

    /// Saves a `BusinessCard` directly to the user's Contacts database, requesting Contacts permission if needed.
    public static func saveToContacts(_ card: BusinessCard) async throws {
        let store = CNContactStore()
        let status = CNContactStore.authorizationStatus(for: .contacts)

        let granted: Bool
        switch status {
        case .authorized:
            granted = true
        case .notDetermined:
            granted = try await store.requestAccess(for: .contacts)
        default:
            granted = false
        }

        guard granted else {
            throw SwiftScanError.parsingFailed(
                feature: "ContactExporter",
                reason: "Contacts access was denied."
            )
        }

        let mutable = makeContact(from: card)
        let saveRequest = CNSaveRequest()
        saveRequest.add(mutable, toContainerWithIdentifier: nil)
        try store.execute(saveRequest)
    }

    private static func splitName(_ fullName: String) -> (prefix: String, given: String, middle: String, family: String, suffix: String) {
        let knownPrefixes: Set<String> = ["dr", "mr", "ms", "mrs", "miss", "prof"]
        let knownSuffixes: Set<String> = ["jr", "sr", "ii", "iii", "iv", "phd", "md", "mba", "cpa"]

        var parts = fullName
            .split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ",;")) }
            .filter { !$0.isEmpty }
        var prefix = ""
        var suffix = ""

        if let first = parts.first {
            let norm = first.lowercased().trimmingCharacters(in: .punctuationCharacters)
            if knownPrefixes.contains(norm) {
                prefix = parts.removeFirst()
            }
        }
        if let last = parts.last, parts.count > 1 {
            let norm = last.lowercased().trimmingCharacters(in: .punctuationCharacters)
            if knownSuffixes.contains(norm) {
                suffix = parts.removeLast()
            }
        }

        switch parts.count {
        case 0:
            return (prefix, "", "", "", suffix)
        case 1:
            return (prefix, parts[0], "", "", suffix)
        case 2:
            return (prefix, parts[0], "", parts[1], suffix)
        default:
            return (prefix, parts.first!, parts.dropFirst().dropLast().joined(separator: " "), parts.last!, suffix)
        }
    }
}
