# Changelog

All notable changes to this app are recorded here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow `pubspec.yaml`.

## [Unreleased]

### Fixed
- People were charged for items nobody had assigned yet; unassigned items and their tax are no longer added to anyone's total.
- Removing a person who had units of an item assigned crashed the app.
- The "Restart" button on the error screen did nothing.
- Splits now add up exactly to the cent.
- Deleting or editing an item now updates the split results immediately.
- Clearer error messages when scanning fails.
- The combined-total picker now ticks people as you tap them.
- Scanning a new bill now resets everyone's totals straight away.

### Changed
- Receipts are scanned with AI through the `scanReceipt` backend (App Check and anonymous sign-in); the app no longer calls Gemini directly or needs any AI key. Builds take Firebase settings instead of `GEMINI_API_KEY`.
- Requires iOS 15 or later (was iOS 13), following the upgrade to Flutter 3.50.3.
- Sharing a split now works on iPad (the share sheet needs an anchor there).
- The Gemini API key is no longer stored in the source code.

### Added
- Free scanning on the phone with Apple Vision, used when AI scanning is off, refused (daily limit, no scans left) or fails. It reads English and Arabic receipts, including Arabic digits, right-to-left layouts and Gulf, Egyptian and other Arab currencies.
- CI on every pull request and an automated TestFlight release workflow.
- Backend for receipt scanning (`scanReceipt` Cloud Function): no API key in the app, App Check, per-user limits and prepaid scan credits. Not used by the app yet.

## [1.0.0] - 2025-09

### Added
- First App Store release.
