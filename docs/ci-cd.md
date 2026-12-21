# CI/CD

These GitHub Actions workflows live in `.github/workflows/`.

| Workflow | Runs when | What it does |
|---|---|---|
| `ci.yml` | Every push to `main`, every pull request, or by hand | `flutter analyze` (fails on errors only), `flutter test`, then an unsigned iOS release build |
| `release-ios.yml` | You push a tag like `v1.0.1`, or start it by hand in the Actions tab | Runs tests, builds a signed release with fastlane and uploads it to **TestFlight** (it does not submit to App Review) |

Both workflows pin **Flutter 3.50.3** in `FLUTTER_VERSION`. Upgrade Flutter on purpose, in its own PR, and change the pin in both workflows together.

## One-time setup for the release workflow

Add these in GitHub: **Settings → Environments → New environment `production` → Add secret**. (Using an environment lets you require your own approval before each release.)

| Secret | Where to get it |
|---|---|
| `ASC_KEY_ID` | App Store Connect → Users and Access → Integrations → App Store Connect API → generate a key with the **App Manager** role. This is the Key ID. |
| `ASC_ISSUER_ID` | Same page, the Issuer ID at the top. |
| `ASC_PRIVATE_KEY` | The full contents of the downloaded `AuthKey_XXXX.p8` file (it can only be downloaded once). |
| `DIST_CERT_P12_BASE64` | In Keychain Access, export your **Apple Distribution** certificate with its private key as a `.p12`, then run `base64 -i cert.p12 \| pbcopy` and paste. |
| `DIST_CERT_P12_PASSWORD` | The password you set when exporting the `.p12`. |

Never commit `.p8`, `.p12` or `.mobileprovision` files; `.gitignore` blocks them.

Release builds need no other settings: receipts are read on the phone. Delete the old `GEMINI_API_KEY` secret and the `FIREBASE_*` repository variables if they exist.

## Releasing

1. Bump `version:` in `pubspec.yaml` when the marketing version changes (e.g. `1.0.1`). The build number is set automatically to the latest TestFlight build + 1.
2. Commit, then tag and push:
   ```bash
   git tag v1.0.1 && git push origin v1.0.1
   ```
3. When the build appears in TestFlight, test it, then submit it for review in App Store Connect.

## Running the release lane locally

```bash
cd ios && bundle install && bundle exec fastlane ios beta
```
It needs the same values as environment variables.
