# Contributing to SwiftScanKit

Thanks for taking the time to contribute. Bug reports, sample card fixtures (with personal info removed), new country ID profiles, and PRs are all welcome.

## Development setup

- Xcode 15 or newer
- Swift 5.9+
- iOS 16.0+ simulator or physical device (camera features require a physical iPhone/iPad)

Clone the repository and open `Package.swift` in Xcode, or build from the command line:

```bash
xcodebuild build -scheme SwiftScanKit -destination 'generic/platform=iOS Simulator'
```

## Code guidelines

- Keep public types `Sendable` and value-based where possible.
- Avoid external dependencies. SwiftScanKit uses Apple system frameworks only.
- Preserve top-left normalized `[0, 1]` coordinates on all public bounding boxes and points.
- Document every `public` declaration with DocC-compatible doc comments.
- Run the test suite before opening a PR. Parser changes should keep test coverage at or above 90%.

## Adding a country ID profile

1. Create a new profile conforming to `IDProfile` under `Sources/SwiftScanKit/IDCard/Profiles/`.
2. Register a static convenience property on `IDCardProfile` if appropriate.
3. Add unit tests with redacted synthetic text fixtures in `Tests/SwiftScanKitTests/`.
4. Document supported fields and known limitations in `README.md`.

## Submitting changes

1. Fork the repository and create a topic branch from `main`.
2. Add or update unit tests covering your change.
3. Keep PRs focused on a single feature or fix.
