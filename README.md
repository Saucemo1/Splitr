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

Bill scanning needs a Gemini API key. It is **never** stored in the repository; pass it at run time:

```bash
flutter run --dart-define=GEMINI_API_KEY=your_key
```

Without a key the app runs, but scanning shows "Bill scanning is temporarily unavailable".

> Any key compiled into an app binary can be extracted. Production builds should call Gemini through a backend; see [SECURITY.md](SECURITY.md).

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
  config/api_config.dart       reads GEMINI_API_KEY from --dart-define
  models/                      bill, item, person and split data types
  controllers/                 bill state and rules (BillSplitController, unit tested)
  services/bill_processor.dart split calculation (pure Dart, unit tested)
  services/gemini_service.dart receipt scanning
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
