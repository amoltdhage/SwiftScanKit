import XCTest
@testable import SwiftScanKit

final class IDCardParserTests: XCTestCase {

    // MARK: - Route A: AAMVA PDF417 Fixture Suite (10+ Payloads)

    func testParseBundledCaliforniaAAMVAFixture() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "aamva_sample_ca", withExtension: "txt"))
        let payload = try String(contentsOf: url, encoding: .utf8)

        let card = try IDCardParser.parse(aamva: payload)
        XCTAssertEqual(card.source, .aamvaBarcode)
        XCTAssertEqual(card.documentType, .driversLicense)
        XCTAssertEqual(card.countryCode, "USA")
        XCTAssertEqual(card.firstName, "JANE")
        XCTAssertEqual(card.middleName, "MARIE")
        XCTAssertEqual(card.lastName, "DOE")
        XCTAssertEqual(card.fullName, "JANE MARIE DOE")
        XCTAssertEqual(card.documentNumber, "D1234567")
        XCTAssertEqual(card.dateOfBirthString, "1992-04-12")
        XCTAssertEqual(card.expiryDateString, "2027-04-12")
        XCTAssertEqual(card.issueDateString, "2022-01-15")
        XCTAssertEqual(card.issuingAuthority, "CA")
        XCTAssertEqual(card.sex, "F")
        XCTAssertEqual(card.eyeColor, "BRN")
        XCTAssertEqual(card.height, "065 in")
        XCTAssertEqual(card.vehicleClass, "D")
        XCTAssertEqual(card.address?.street, "742 EVERGREEN TERRACE")
        XCTAssertEqual(card.address?.city, "SAN FRANCISCO")
        XCTAssertEqual(card.address?.state, "CA")
        XCTAssertEqual(card.address?.postalCode, "94105")
        XCTAssertEqual(card.additionalFields["ZCB"], "BRN")
        XCTAssertEqual(card.confidence, 1.0)
    }

    func testParseMultipleStateAndCanadianAAMVAStrings() throws {
        let payloads: [(payload: String, docNum: String, name: String, state: String, country: String, dob: String, type: IDDocumentType)] = [
            // 1. Texas DL
            (
                "@\n\u{1E}\rANSI 636015080001DL00000000DLDAQ12345678\nDCSMILLER\nDACALEX\nDBD02012021\nDBB07191988\nDBA07192029\nDBC1\nDAG100 CONGRESS AVE\nDAIAUSTIN\nDAJTX\nDAK78701\nDCGUSA\r",
                "12345678", "ALEX MILLER", "TX", "USA", "1988-07-19", .driversLicense
            ),
            // 2. New York DL
            (
                "@\n\u{1E}\rANSI 636001100001DL00000000DLDAQ987654321\nDCSCARTER\nDACELENA\nDADRAE\nDBD05102023\nDBB11031995\nDBA11032031\nDBC2\nDAG350 FIFTH AVE\nDAINEW YORK\nDAJNY\nDAK10118\nDCGUSA\r",
                "987654321", "ELENA RAE CARTER", "NY", "USA", "1995-11-03", .driversLicense
            ),
            // 3. Florida DL
            (
                "@\n\u{1E}\rANSI 636010090001DL00000000DLDAQF123456789012\nDCSGARCIA\nDACMATEO\nDBB08251990\nDBA08252028\nDBC1\nDAIMIAMI\nDAJFL\nDAK33131\nDCGUSA\r",
                "F123456789012", "MATEO GARCIA", "FL", "USA", "1990-08-25", .driversLicense
            ),
            // 4. Illinois State ID (ID subfile)
            (
                "@\n\u{1E}\rANSI 636035090001ID00000000IDDAQS555111222\nDCSOKAFOR\nDACCHIDI\nDBB03141984\nDBA03142029\nDBC1\nDAICHICAGO\nDAJIL\nDAK60601\nDCGUSA\r",
                "S555111222", "CHIDI OKAFOR", "IL", "USA", "1984-03-14", .stateID
            ),
            // 5. Ontario Canada DL (CCYYMMDD date format)
            (
                "@\n\u{1E}\rANSI 636012080001DL00000000DLDAQB9988776655\nDCSTREMBLAY\nDACLUCAS\nDBB19910630\nDBA20280630\nDBD20230630\nDBC1\nDAITORONTO\nDAJON\nDAKM5V2T6\nDCGCAN\r",
                "B9988776655", "LUCAS TREMBLAY", "ON", "CAN", "1991-06-30", .driversLicense
            ),
            // 6. Legacy AAMVA v01 using DAA comma-separated full name
            (
                "@\n\u{1E}\rANSI 636045010001DL00000000DLDAQWDL998877\nDAAPARKER,PETER,BENJAMIN\nDBB19890810\nDBA20270810\nDBC1\nDAISEATTLE\nDAJWA\nDAK98101\nDCGUSA\r",
                "WDL998877", "PETER BENJAMIN PARKER", "WA", "USA", "1989-08-10", .driversLicense
            ),
            // 7. Arizona DL with secondary street line DAH
            (
                "@\n\u{1E}\rANSI 636026090001DL00000000DLDAQD09876543\nDCSNGUYEN\nDACLINH\nDBB01091997\nDBA01092032\nDBC2\nDAG400 E VAN BUREN ST\nDAHAPT 5B\nDAIPHOENIX\nDAJAZ\nDAK85004\nDCGUSA\r",
                "D09876543", "LINH NGUYEN", "AZ", "USA", "1997-01-09", .driversLicense
            ),
            // 8. Non-binary sex code 9 -> X
            (
                "@\n\u{1E}\rANSI 636014090001DL00000000DLDAQX7766554\nDCSROWE\nDACJORDAN\nDBB12122000\nDBA12122028\nDBC9\nDAIOAKLAND\nDAJCA\nDAK94612\nDCGUSA\r",
                "X7766554", "JORDAN ROWE", "CA", "USA", "2000-12-12", .driversLicense
            ),
            // 9. Driver's license with endorsements & restrictions
            (
                "@\n\u{1E}\rANSI 636014090001DL00000000DLDAQM1122334\nDCSSILVA\nDACRAFAEL\nDCAM\nDCBB\nDCDN\nDBB05051985\nDBA05052029\nDBC1\nDCGUSA\r",
                "M1122334", "RAFAEL SILVA", "CA", "USA", "1985-05-05", .driversLicense
            ),
            // 10. AAMVA payload with inferred authority from IIN when DAJ omitted
            (
                "@\n\u{1E}\rANSI 636015090001DL00000000DLDAQTX889900\nDCSLOPEZ\nDACSOFIA\nDBB09201993\nDBA09202029\nDBC2\nDCGUSA\r",
                "TX889900", "SOFIA LOPEZ", "TX", "USA", "1993-09-20", .driversLicense
            )
        ]

        for entry in payloads {
            let card = try IDCardParser.parse(aamva: entry.payload)
            XCTAssertEqual(card.documentNumber, entry.docNum)
            XCTAssertEqual(card.fullName, entry.name)
            XCTAssertEqual(card.issuingAuthority, entry.state)
            XCTAssertEqual(card.countryCode, entry.country)
            XCTAssertEqual(card.dateOfBirthString, entry.dob)
            XCTAssertEqual(card.documentType, entry.type)
        }
    }

    func testInvalidAAMVAPayloadsThrowParsingFailed() {
        XCTAssertThrowsError(try IDCardParser.parse(aamva: ""))
        XCTAssertThrowsError(try IDCardParser.parse(aamva: "NOT_AN_AAMVA_BARCODE"))
        XCTAssertThrowsError(try IDCardParser.parse(aamva: "@\n\u{1E}\rANSI 636014090001DL00000000DLDCGUSA\r"))
    }

    // MARK: - Redaction Helper

    func testIDCardRedactionMasksSensitivePII() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "aamva_sample_ca", withExtension: "txt"))
        let payload = try String(contentsOf: url, encoding: .utf8)
        let card = try IDCardParser.parse(aamva: payload)
        let masked = card.redacted()

        XCTAssertEqual(masked.fullName, card.fullName)
        XCTAssertEqual(masked.documentNumber, "••••4567")
        XCTAssertNil(masked.dateOfBirth)
        XCTAssertEqual(masked.dateOfBirthString, "••••-••-••")
        XCTAssertEqual(masked.address?.street, "•••• ••••••")
        XCTAssertEqual(masked.address?.city, "SAN FRANCISCO")
        XCTAssertEqual(masked.rawPayload, "[REDACTED]")
        XCTAssertTrue(masked.additionalFields["DAQ"]?.hasPrefix("•") == true)
    }

    // MARK: - Route B: Visual ID Profiles

    func testIndiaPANCardVisualProfile() throws {
        let panText = """
        INCOME TAX DEPARTMENT
        GOVT. OF INDIA
        Name: AMOL DHAGE
        Father's Name: RAJESH DHAGE
        14/08/1995
        Permanent Account Number
        ABCDE1234F
        """
        let card = try IDCardParser.parse(text: panText, profile: .india)
        XCTAssertEqual(card.documentType, .taxID)
        XCTAssertEqual(card.countryCode, "IND")
        XCTAssertEqual(card.documentNumber, "ABCDE1234F")
        XCTAssertEqual(card.fullName, "Amol Dhage")
        XCTAssertEqual(card.dateOfBirthString, "1995-08-14")
        XCTAssertEqual(card.additionalFields["FATHER_NAME"], "Rajesh Dhage")
    }

    func testIndiaAadhaarCardVisualProfile() throws {
        let aadhaarText = """
        Government of India
        Unique Identification Authority of India
        Aarav Sharma
        DOB: 22/05/1991
        MALE
        4991 1866 5246
        """
        let card = try IDCardParser.parse(text: aadhaarText, profile: .india)
        XCTAssertEqual(card.documentType, .nationalID)
        XCTAssertEqual(card.documentNumber, "4991 1866 5246")
        XCTAssertEqual(card.fullName, "Aarav Sharma")
        XCTAssertEqual(card.dateOfBirthString, "1991-05-22")
        XCTAssertEqual(card.sex, "M")
        XCTAssertGreaterThanOrEqual(card.confidence, 0.8)
    }

    func testIndiaProfileRejectsUnrelatedTextRatherThanGuessing() {
        let junkText = """
        Coffee Receipt
        Espresso 4.50
        Thank you!
        """
        XCTAssertThrowsError(try IDCardParser.parse(text: junkText, profile: .india)) { error in
            if case .parsingFailed(let feature, _) = error as? SwiftScanError {
                XCTAssertEqual(feature, "IDCardParser")
            } else {
                XCTFail("Expected parsingFailed, got \(error)")
            }
        }
    }

    func testUSLicenseVisualProfile() throws {
        let ocrText = """
        CALIFORNIA DRIVER LICENSE
        DLN: D9876543
        1 DOE
        2 JANE
        DOB: 04/12/1992
        EXP: 04/12/2027
        742 EVERGREEN TERRACE
        SAN FRANCISCO, CA 94105
        SEX: F
        """
        let card = try IDCardParser.parse(text: ocrText, profile: .us)
        XCTAssertEqual(card.documentType, .driversLicense)
        XCTAssertEqual(card.documentNumber, "D9876543")
        XCTAssertEqual(card.fullName, "Jane Doe")
        XCTAssertEqual(card.dateOfBirthString, "1992-04-12")
        XCTAssertEqual(card.expiryDateString, "2027-04-12")
        XCTAssertEqual(card.sex, "F")
        XCTAssertEqual(card.issuingAuthority, "CA")
    }

    func testGenericProfilePassportMRZ() throws {
        let mrz = """
        P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<
        L898902C36UTO7408122F1204159ZE184226B<<<<<10
        """
        let card = try IDCardParser.parse(text: mrz, profile: .generic)
        XCTAssertEqual(card.documentType, .passport)
        XCTAssertEqual(card.countryCode, "UTO")
        XCTAssertEqual(card.lastName, "Eriksson")
        XCTAssertEqual(card.firstName, "Anna Maria")
        XCTAssertEqual(card.documentNumber, "L898902C3")
        XCTAssertEqual(card.sex, "F")
        XCTAssertEqual(card.dateOfBirthString, "1974-08-12")
        XCTAssertEqual(card.expiryDateString, "2012-04-15")
    }

    func testGenericProfileLabeledFieldsAndErrorCases() throws {
        let labeled = """
        NATIONAL IDENTITY CARD
        Full Name: CLARA HENDERSON
        Document No: NID-778899
        Date of Birth: 1990-05-14
        Expiry Date: 2030-05-14
        """
        let card = try IDCardParser.parse(text: labeled, profile: .generic)
        XCTAssertEqual(card.fullName, "Clara Henderson")
        XCTAssertEqual(card.documentNumber, "NID-778899")
        XCTAssertEqual(card.dateOfBirthString, "1990-05-14")
        XCTAssertEqual(card.expiryDateString, "2030-05-14")

        XCTAssertThrowsError(try IDCardParser.parse(text: "   ", profile: .generic))
        XCTAssertThrowsError(try IDCardParser.parse(text: "Only one random line", profile: .generic))
    }

    func testIndiaDrivingLicenceAndYearOfBirthAadhaar() throws {
        let dlText = """
        INDIAN UNION DRIVING LICENCE
        MH1220150012345
        Name: SNEHA KULKARNI
        DOB: 12/03/1993
        Valid Till: 12/03/2035
        """
        let dl = try IDCardParser.parse(text: dlText, profile: .india)
        XCTAssertEqual(dl.documentType, .driversLicense)
        XCTAssertEqual(dl.documentNumber, "MH1220150012345")
        XCTAssertEqual(dl.fullName, "Sneha Kulkarni")
        XCTAssertEqual(dl.dateOfBirthString, "1993-03-12")
        XCTAssertEqual(dl.expiryDateString, "2035-03-12")

        let yobAadhaar = """
        GOVERNMENT OF INDIA
        Kiran Rao
        Year of Birth: 1987
        FEMALE
        9999 4444 2222
        """
        let aadhaar = try IDCardParser.parse(text: yobAadhaar, profile: .india)
        XCTAssertEqual(aadhaar.documentType, .nationalID)
        XCTAssertEqual(aadhaar.documentNumber, "9999 4444 2222")
        XCTAssertEqual(aadhaar.dateOfBirthString, "1987")
        XCTAssertEqual(aadhaar.sex, "F")
    }

    func testIndiaVoterIDProfile() throws {
        let epicText = """
        ELECTION COMMISSION OF INDIA
        ELECTOR PHOTO IDENTITY CARD
        ABC1234567
        Name: VIKAS DESHMUKH
        DOB: 09/11/1990
        MALE
        """
        let card = try IDCardParser.parse(text: epicText, profile: .india)
        XCTAssertEqual(card.documentType, .nationalID)
        XCTAssertEqual(card.countryCode, "IND")
        XCTAssertEqual(card.documentNumber, "ABC1234567")
        XCTAssertEqual(card.fullName, "Vikas Deshmukh")
        XCTAssertEqual(card.dateOfBirthString, "1990-11-09")
        XCTAssertEqual(card.sex, "M")
        XCTAssertEqual(card.additionalFields["EPIC"], "ABC1234567")
    }

    func testUSStateIDVisualProfileAndCustomProfile() throws {
        let stateID = """
        CALIFORNIA IDENTIFICATION CARD
        NAME: ROBERT CHEN
        LIC: I9988776
        DOB
        07/04/1985
        EXP: 07/04/2030
        """
        let card = try IDCardParser.parse(text: stateID, profile: .us)
        XCTAssertEqual(card.documentType, .stateID)
        XCTAssertEqual(card.fullName, "Robert Chen")
        XCTAssertEqual(card.documentNumber, "I9988776")
        XCTAssertEqual(card.dateOfBirthString, "1985-07-04")
        XCTAssertEqual(card.expiryDateString, "2030-07-04")

        XCTAssertThrowsError(try IDCardParser.parse(text: "Random text", profile: .us))

        struct TestCustomProfile: IDProfile {
            let name = "TestCustom"
            let countryCode: String? = "GBR"
            func parse(recognizedText: RecognizedText) throws -> IDCard {
                IDCard(documentType: .nationalID, source: .visualOCR, countryCode: "GBR", fullName: "Custom Holder", confidence: 0.9, rawPayload: recognizedText.text)
            }
        }
        let custom = try IDCardParser.parse(text: "GBR ID", profile: .custom(TestCustomProfile()))
        XCTAssertEqual(custom.countryCode, "GBR")
        XCTAssertEqual(custom.fullName, "Custom Holder")
    }
}
