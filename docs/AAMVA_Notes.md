# AAMVA PDF417 Parsing Notes & Legal Disclaimer

## Overview

North American driver's licenses and state/provincial identification cards encode structured identity data inside a PDF417 2D barcode on the back of the card following the **AAMVA DL/ID Card Design Standard** (versions 01 through 10+).

When scanned via `BarcodeScanner` (or passed as a raw string to `IDCardParser.parse(aamva:)`), `AAMVAParser` validates the ANSI header, reads subfile directory entries (`DL`, `ID`, and jurisdiction-specific `Z*` subfiles), normalizes `MMDDCCYY` and `CCYYMMDD` dates, and maps standard element codes into a typed `IDCard` struct.

## Standard Fields Parsed

| AAMVA Code | `IDCard` Property | Description |
|---|---|---|
| `DAQ` | `documentNumber` | Driver's license / ID number |
| `DCS` / `DAB` | `lastName` | Family / last name |
| `DAC` / `DCT` | `firstName` | Given / first name |
| `DAD` | `middleName` | Middle name(s) |
| `DAA` | `fullName` (fallback) | Full name string (legacy AAMVA v1/v2) |
| `DBB` | `dateOfBirth` / `dateOfBirthString` | Date of birth |
| `DBA` | `expiryDate` / `expiryDateString` | Document expiration date |
| `DBD` | `issueDate` / `issueDateString` | Document issue date |
| `DAG`, `DAH` | `address.street` | Street address lines 1 & 2 |
| `DAI` | `address.city` | City |
| `DAJ` | `address.state` / `issuingAuthority` | State / province code |
| `DAK` | `address.postalCode` | Postal / ZIP code |
| `DCG` | `countryCode` | Issuing country (`USA`, `CAN`) |
| `DBC` | `sex` | Sex (`M`, `F`, `X`) |
| `DAY` | `eyeColor` | Eye color code |
| `DAZ` | `hairColor` | Hair color code |
| `DAU` | `height` | Height |
| `DAW` | `weight` | Weight |
| `DCA` | `vehicleClass` | Vehicle class |
| `DCB` | `restrictions` | License restrictions |
| `DCD` | `endorsements` | License endorsements |

All parsed element codes—including jurisdiction-specific `Z*` fields—remain accessible in `IDCard.additionalFields`.

## Privacy & Redaction

Use `idCard.redacted()` whenever logging, caching, or displaying preview states where full document numbers, dates of birth, street addresses, or raw barcode strings should not be retained.

## Legal-Use Disclaimer

Reading and parsing an AAMVA barcode on a physical card presented by its holder is standard across age-verification, onboarding, and hospitality workflows. However, retention, storage, and transmission of driver's license data are regulated in many jurisdictions (including state-level Driver's Privacy Protection laws, GDPR, and India's Aadhaar Act restrictions on storing Aadhaar numbers). Consumers of SwiftScanKit are solely responsible for ensuring their collection, user consent, redaction, and retention practices comply with applicable local laws and App Store review guidelines.
