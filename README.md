# Splitr

[![CI](https://github.com/Saucemo1/Splitr/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Saucemo1/Splitr/actions/workflows/ci.yml)

Splitr is an iOS app for splitting a restaurant bill. Take a photo of the receipt; the app reads the items, taxes and service charges, and you assign items to people to see who owes what. It is live on the App Store.

## Features

- Bill scanning with Google Gemini (items, quantities, prices, taxes, discounts, service charges, currency)
- Assign whole items, share an item between people, or assign individual units (2 of 3 beers)
- Taxes, service charges and discounts split in proportion to what each person had
- Edit or delete scanned items before splitting
- Share the breakdown through any messaging app

## Requirements

| Tool | Version |
|---|---|
| Flutter | **3.50.3** (stable) |
| Xcode | 16 or newer |
| iOS deployment target | 15.0 |

## Getting started

```bash
flutter pub get
```

```bash
flutter run
```

With no other settings the app reads receipts on the phone with Apple Vision (free, offline). For AI scanning through the backend, pass the Firebase app settings at build time; see [docs/backend.md](docs/backend.md#connect-the-app). The app never holds an AI key.

## Development

```bash
dart format lib test          # format
flutter analyze               # must report "No issues found!"
flutter test                  # unit and widget tests
```

CI runs all three on every push and pull request, plus an unsigned iOS build. `main` is protected: every change goes through a pull request with passing checks. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Project layout

```
lib/
  main.dart                    app entry, error screen
  config/firebase_config.dart  Firebase settings from --dart-define
  models/                      bill, item, person and split data types
  controllers/                 bill state and rules (BillSplitController, unit tested)
  services/bill_processor.dart split calculation (pure Dart, unit tested)
  services/smart_scanner.dart  AI scan via the backend, else on the phone
  services/receipt_text_parser.dart  turns Apple Vision text into a bill
  ios/Runner/AppDelegate.swift Apple Vision text recognition
  screens/                     main screen; its sections in screens/bill_splitter/
  widgets/, ui/, theme/        UI components and styling
test/                          tests
functions/                     backend: scanReceipt Cloud Function (TypeScript)
firestore.rules                who can read and write backend data
ios/fastlane/                  release lane used by CI
docs/                          release, testing and App Store guides
design/app-icons/              source app icon exports
```

## Backend

Receipt scanning is moving behind a Firebase Cloud Function so no API key ships in the app. Setup, local emulators and deploys: [docs/backend.md](docs/backend.md).

## Releasing

Push a version tag (for example `v1.0.1`) to build and upload to TestFlight. Setup and secrets: [docs/ci-cd.md](docs/ci-cd.md). Changes are recorded in [CHANGELOG.md](CHANGELOG.md).
