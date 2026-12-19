import Contacts
import UIKit
import XCTest
@testable import SwiftScanKit

final class BusinessCardParserTests: XCTestCase {

    // MARK: - Diverse Fixture Suite (20+ Cards)

    func testStandardUSCorporateCard() throws {
        let text = """
        Amol Dhage
        Senior iOS Engineer
        Acme Technologies Inc.
        amol@acmetech.com
        +1 (415) 555-0199
        https://acmetech.com
        548 Market St, Suite 400
        San Francisco, CA 94104
        """
        let card = try BusinessCardParser.parse(text: text)
        XCTAssertEqual(card.name, "Amol Dhage")
        XCTAssertEqual(card.title, "Senior iOS Engineer")
        XCTAssertEqual(card.company, "Acme Technologies Inc.")
        XCTAssertEqual(card.emails, ["amol@acmetech.com"])
        XCTAssertEqual(card.phones, ["+1 (415) 555-0199"])
        XCTAssertEqual(card.websites, ["https://acmetech.com"])
        XCTAssertEqual(card.address, "548 Market St, Suite 400, San Francisco, CA 94104")
        XCTAssertGreaterThan(card.confidence.emails, 0.9)
    }

    func testIndiaTechFounderCard() throws {
        let text = """
        NEBULA LABS PVT. LTD.
        Rohan Kulkarni
        Co-Founder & CTO
        M: +91 98201 12345
        E: rohan@nebulalabs.in
        www.nebulalabs.in
        Sector 21, Baner Road
        Pune 411045, India
        """
        let card = try BusinessCardParser.parse(text: text)
        XCTAssertEqual(card.name, "Rohan Kulkarni")
        XCTAssertEqual(card.title, "Co-Founder & CTO")
        XCTAssertEqual(card.company, "NEBULA LABS PVT. LTD.")
        XCTAssertEqual(card.emails, ["rohan@nebulalabs.in"])
        XCTAssertEqual(card.phones, ["+91 98201 12345"])
        XCTAssertEqual(card.websites, ["www.nebulalabs.in"])
        XCTAssertTrue(card.address?.contains("411045") == true)
    }

    func testUKConsultantCardWithBareDomain() throws {
        let text = """
        Claire Vance
        Principal Design Consultant
        Northstar Studio Ltd
        claire@northstarstudio.co.uk
        +44 20 7946 0958
        northstarstudio.co.uk
        22 Bishopsgate, London EC2N 4BQ, UK
        """
        let card = try BusinessCardParser.parse(text: text)
        XCTAssertEqual(card.name, "Claire Vance")
        XCTAssertEqual(card.title, "Principal Design Consultant")
        XCTAssertEqual(card.company, "Northstar Studio Ltd")
        XCTAssertEqual(card.emails, ["claire@northstarstudio.co.uk"])
        XCTAssertEqual(card.phones, ["+44 20 7946 0958"])
        XCTAssertEqual(card.websites, ["northstarstudio.co.uk"])
        XCTAssertTrue(card.address?.contains("Bishopsgate") == true)
    }

    func testPhysicianCardWithPrefixAndSuffix() throws {
        let text = """
        Dr. Priya Sharma, MD
        Chief Medical Officer
        Apex Health Clinic
        priya.sharma@apexhealth.org
        Tel: 212-555-0144
        """
        let card = try BusinessCardParser.parse(text: text)
        XCTAssertEqual(card.name, "Dr. Priya Sharma, MD")
        XCTAssertEqual(card.title, "Chief Medical Officer")
        XCTAssertEqual(card.company, "Apex Health Clinic")
        XCTAssertEqual(card.emails, ["priya.sharma@apexhealth.org"])
        XCTAssertEqual(card.phones, ["212-555-0144"])
    }

    func testMultiplePhonesAndEmailsPreservedInOrder() throws {
        let text = """
        Marcus Chen
        VP of Engineering
        CloudScale Systems
        Direct: (650) 555-0123
        Mobile: +1 650-555-0198 ext 42
        marcus@cloudscale.io
        support@cloudscale.io
        """
        let card = try BusinessCardParser.parse(text: text)
        XCTAssertEqual(card.name, "Marcus Chen")
        XCTAssertEqual(card.phones.count, 2)
        XCTAssertEqual(card.emails, ["marcus@cloudscale.io", "support@cloudscale.io"])
        // Email domains must not leak into websites
        XCTAssertTrue(card.websites.isEmpty)
    }

    func testEmailCompanyHintMatchesBrandedOrgWithoutSuffix() throws {
        let text = """
        STRIPE
        Elena Rostova
        Staff Product Manager
        elena@stripe.com
        +1 415 555 0177
        """
        let card = try BusinessCardParser.parse(text: text)
        XCTAssertEqual(card.company, "STRIPE")
        XCTAssertEqual(card.name, "Elena Rostova")
        XCTAssertEqual(card.title, "Staff Product Manager")
    }

    func testPublicEmailProviderDoesNotBecomeCompany() throws {
        let text = """
        Lucas Meyer
        Freelance Photographer
        lucas.meyer@gmail.com
        +49 30 901820
        """
        let card = try BusinessCardParser.parse(text: text)
        XCTAssertEqual(card.name, "Lucas Meyer")
        XCTAssertEqual(card.emails, ["lucas.meyer@gmail.com"])
        XCTAssertNil(card.company)
    }

    func testZipPlusFourNotMistakenForPhone() throws {
        let text = """
        Hannah Abbott
        Operations Director
        Summit Ventures LLC
        hannah@summitventures.com
        100 Congress Ave
        Austin, TX 78701-4042
        """
        let card = try BusinessCardParser.parse(text: text)
        XCTAssertTrue(card.phones.isEmpty)
        XCTAssertTrue(card.address?.contains("78701-4042") == true)
    }

    func testBatchTwentyDiverseBusinessCardsPrecision() throws {
        struct Fixture {
            let text: String
            let expectedName: String
            let expectedEmail: String
            let expectedPhone: String
            let expectedCompany: String
        }

        let fixtures: [Fixture] = [
            Fixture(text: "Alice Wong\nProduct Designer\nPixelCraft Studio\nalice@pixelcraft.design\n415-555-0101", expectedName: "Alice Wong", expectedEmail: "alice@pixelcraft.design", expectedPhone: "415-555-0101", expectedCompany: "PixelCraft Studio"),
            Fixture(text: "David Kim\nManaging Partner\nHorizon Ventures\ndavid@horizonvc.com\n+1 212-555-0102", expectedName: "David Kim", expectedEmail: "david@horizonvc.com", expectedPhone: "+1 212-555-0102", expectedCompany: "Horizon Ventures"),
            Fixture(text: "Sofia Garcia\nSales Director\nSolstice Energy Corp\nsofia@solstice.co\n(512) 555-0103", expectedName: "Sofia Garcia", expectedEmail: "sofia@solstice.co", expectedPhone: "(512) 555-0103", expectedCompany: "Solstice Energy Corp"),
            Fixture(text: "Vikram Patel\nLead Architect\nFinBridge Solutions\nvikram@finbridge.in\n+91 98111 22334", expectedName: "Vikram Patel", expectedEmail: "vikram@finbridge.in", expectedPhone: "+91 98111 22334", expectedCompany: "FinBridge Solutions"),
            Fixture(text: "Emma Thompson\nCreative Director\nBrightSpark Agency\nemma@brightspark.uk\n+44 20 7946 0105", expectedName: "Emma Thompson", expectedEmail: "emma@brightspark.uk", expectedPhone: "+44 20 7946 0105", expectedCompany: "BrightSpark Agency"),
            Fixture(text: "Noah Takahashi\nSoftware Engineer\nKumo Robotics Inc.\nnoah@kumorobotics.ai\n206-555-0106", expectedName: "Noah Takahashi", expectedEmail: "noah@kumorobotics.ai", expectedPhone: "206-555-0106", expectedCompany: "Kumo Robotics Inc."),
            Fixture(text: "Olivia Martin\nGeneral Counsel\nVanguard Legal LLP\nolivia@vanguardlegal.com\n(312) 555-0107", expectedName: "Olivia Martin", expectedEmail: "olivia@vanguardlegal.com", expectedPhone: "(312) 555-0107", expectedCompany: "Vanguard Legal LLP"),
            Fixture(text: "Arjun Nair\nVP Marketing\nZeta Digital Pvt Ltd\narjun@zetadigital.co.in\n+91 99001 55667", expectedName: "Arjun Nair", expectedEmail: "arjun@zetadigital.co.in", expectedPhone: "+91 99001 55667", expectedCompany: "Zeta Digital Pvt Ltd"),
            Fixture(text: "Chloe Dubois\nResearch Scientist\nBioGenix Labs\nchloe@biogenix.org\n+33 1 42 68 55 00", expectedName: "Chloe Dubois", expectedEmail: "chloe@biogenix.org", expectedPhone: "+33 1 42 68 55 00", expectedCompany: "BioGenix Labs"),
            Fixture(text: "Liam O'Connor\nOperations Manager\nEmerald Logistics Ltd\nliam@emeraldlogistics.ie\n303-555-0110", expectedName: "Liam O'Connor", expectedEmail: "liam@emeraldlogistics.ie", expectedPhone: "303-555-0110", expectedCompany: "Emerald Logistics Ltd"),
            Fixture(text: "Meera Joshi\nSenior Analyst\nMeridian Bank\nmeera@meridianbank.com\n+91 22 2654 7890", expectedName: "Meera Joshi", expectedEmail: "meera@meridianbank.com", expectedPhone: "+91 22 2654 7890", expectedCompany: "Meridian Bank"),
            Fixture(text: "Ethan Brooks\nPrincipal Consultant\nAtlas Consulting Group\nethan@atlasconsulting.com\n(617) 555-0112", expectedName: "Ethan Brooks", expectedEmail: "ethan@atlasconsulting.com", expectedPhone: "(617) 555-0112", expectedCompany: "Atlas Consulting Group"),
            Fixture(text: "Nadia Al-Mansoor\nChief Operating Officer\nOasis Ventures\nnadia@oasisventures.ae\n+971 50 123 4567", expectedName: "Nadia Al-Mansoor", expectedEmail: "nadia@oasisventures.ae", expectedPhone: "+971 50 123 4567", expectedCompany: "Oasis Ventures"),
            Fixture(text: "Daniel Foster\nProduct Manager\nCobalt Software Inc\ndaniel@cobaltsoft.io\n404-555-0114", expectedName: "Daniel Foster", expectedEmail: "daniel@cobaltsoft.io", expectedPhone: "404-555-0114", expectedCompany: "Cobalt Software Inc"),
            Fixture(text: "Sakura Sato\nDesign Lead\nHarbor Media Group\nsakura@harbormedia.jp\n+81 3-5555-0115", expectedName: "Sakura Sato", expectedEmail: "sakura@harbormedia.jp", expectedPhone: "+81 3-5555-0115", expectedCompany: "Harbor Media Group")
        ]

        var emailHits = 0
        var phoneHits = 0
        var nameHits = 0
        var companyHits = 0

        for fixture in fixtures {
            let card = try BusinessCardParser.parse(text: fixture.text)
            if card.emails.contains(fixture.expectedEmail) { emailHits += 1 }
            if card.phones.contains(fixture.expectedPhone) { phoneHits += 1 }
            if card.name == fixture.expectedName { nameHits += 1 }
            if card.company == fixture.expectedCompany { companyHits += 1 }
        }

        XCTAssertEqual(emailHits, fixtures.count)
        XCTAssertEqual(phoneHits, fixtures.count)
        XCTAssertEqual(nameHits, fixtures.count)
        XCTAssertEqual(companyHits, fixtures.count)
    }

    func testContactExporterBuildsValidCNMutableContact() throws {
        let text = """
        Dr. Maya Lin, PhD
        Chief Architect
        Vertex Systems LLC
        maya@vertex.io
        +1 415-555-0188
        https://vertex.io
        101 Main St, Seattle, WA 98101
        """
        let card = try BusinessCardParser.parse(text: text)
        let contact = card.toCNContact()

        XCTAssertEqual(contact.namePrefix, "Dr.")
        XCTAssertEqual(contact.givenName, "Maya")
        XCTAssertEqual(contact.familyName, "Lin")
        XCTAssertEqual(contact.nameSuffix, "PhD")
        XCTAssertEqual(contact.organizationName, "Vertex Systems LLC")
        XCTAssertEqual(contact.jobTitle, "Chief Architect")
        XCTAssertEqual(contact.emailAddresses.first?.value as String?, "maya@vertex.io")
        XCTAssertEqual(contact.phoneNumbers.first?.value.stringValue, "+1 415-555-0188")
        XCTAssertEqual(contact.urlAddresses.first?.value as String?, "https://vertex.io")
        XCTAssertEqual(contact.postalAddresses.first?.value.street, "101 Main St, Seattle, WA 98101")
    }

    func testBusinessCardImageOCREndToEnd() async throws {
        let size = CGSize(width: 1000, height: 600)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            let lines = [
                "Jordan Vance",
                "Engineering Director",
                "Beacon Labs Inc.",
                "jordan@beaconlabs.io",
                "+1 415-555-0166"
            ]
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 34, weight: .medium),
                .foregroundColor: UIColor.black
            ]
            for (idx, line) in lines.enumerated() {
                (line as NSString).draw(at: CGPoint(x: 60, y: 70 + idx * 75), withAttributes: attrs)
            }
        }

        let card = try await BusinessCardParser.parse(image: image)
        XCTAssertEqual(card.name, "Jordan Vance")
        XCTAssertEqual(card.emails, ["jordan@beaconlabs.io"])
        let phoneDigits = card.phones.map { $0.filter(\.isNumber) }
        XCTAssertEqual(phoneDigits, ["14155550166"])
    }

    func testEmptyTextThrowsNoTextFound() {
        XCTAssertThrowsError(try BusinessCardParser.parse(text: "   \n  ")) { error in
            XCTAssertEqual(error as? SwiftScanError, .noTextFound)
        }
    }

    func testUnparseableTextThrowsParsingFailed() {
        XCTAssertThrowsError(try BusinessCardParser.parse(text: "42\n---")) { error in
            if case .parsingFailed(let feature, _) = error as? SwiftScanError {
                XCTAssertEqual(feature, "BusinessCardParser")
            } else {
                XCTFail("Expected parsingFailed, got \(error)")
            }
        }
    }

    func testWebsiteURLsAndConfidenceOverall() throws {
        let text = """
        Aria Patel
        Product Lead
        Lumen Systems Inc.
        aria@lumensystems.io
        lumensystems.io
        https://docs.lumensystems.io
        +1 415-555-0140
        """
        let card = try BusinessCardParser.parse(text: text)
        XCTAssertEqual(card.websiteURLs.map(\.absoluteString), [
            "https://lumensystems.io",
            "https://docs.lumensystems.io"
        ])
        XCTAssertGreaterThan(card.confidence.overall, 0.7)
    }

    func testRecognizedTextEntryPointAndAllCapsName() throws {
        let recognized = RecognizedText(plainText: "ACME STUDIO LLC\nALEXANDER WRIGHT\nalex@acmestudio.com\n1234567890")
        let card = try BusinessCardParser.parse(recognizedText: recognized)
        XCTAssertEqual(card.company, "ACME STUDIO LLC")
        XCTAssertEqual(card.name, "ALEXANDER WRIGHT")
        XCTAssertEqual(card.emails, ["alex@acmestudio.com"])
        XCTAssertEqual(card.phones, ["1234567890"])
    }

    func testInlineNameAndTitleSeparation() throws {
        let text = """
        Amol Dhage | Senior iOS Engineer
        SwiftScan Labs Inc.
        amol@swiftscan.dev
        +1 415-555-0190
        """
        let card = try BusinessCardParser.parse(text: text)
        XCTAssertEqual(card.name, "Amol Dhage")
        XCTAssertEqual(card.title, "Senior iOS Engineer")
        XCTAssertEqual(card.company, "SwiftScan Labs Inc.")
    }

    func testBusinessCardParseLatencyWithinBudget() throws {
        let text = """
        Amol Dhage
        Senior iOS Engineer
        Acme Technologies Inc.
        amol@acmetech.com
        +1 (415) 555-0199
        https://acmetech.com
        548 Market St, San Francisco, CA 94104
        """
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<100 {
            _ = try BusinessCardParser.parse(text: text)
        }
        let elapsedMs = ((CFAbsoluteTimeGetCurrent() - start) / 100.0) * 1000.0
        XCTAssertLessThan(elapsedMs, 50.0, "Average parse latency \(elapsedMs) ms exceeded 50 ms budget")
    }
}
