---
name: Parse accuracy report
about: Report a misparsed business card or ID card (please redact any real personal data)
title: "[Parser] "
labels: parser-accuracy
---

> **Privacy notice:** Do not attach unredacted photos of real IDs or private contact details. Replace real names, numbers, and addresses with synthetic values that preserve the same layout.

## Parser
- [ ] BusinessCardParser
- [ ] IDCardParser (AAMVA)
- [ ] IDCardParser (Visual OCR)

## Input text (redacted/synthetic)
```text
Paste the raw OCR text or AAMVA string here with sensitive values replaced.
```

## Actual output
What SwiftScanKit returned.

## Expected output
What fields should have been extracted.
