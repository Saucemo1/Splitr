# Backend

Splitr's backend is one Firebase Cloud Function, `scanReceipt`. The app sends it a receipt photo; it reads the receipt with Gemini and sends back the bill. It replaces calling Gemini from the app, so **no API key ships in the app, or exists at all**: the function signs in to Vertex AI as its own Google service account.

Code: [`functions/`](../functions) (TypeScript). Security rules: [`firestore.rules`](../firestore.rules). Firebase config: [`firebase.json`](../firebase.json).

## What protects it

| Layer | What it stops |
|---|---|
| **App Check** (App Attest) | Calls from anything but the genuine Splitr app from the App Store |
| **Firebase Auth** (anonymous) | Calls without a user; each install gets an ID without a sign-up screen |
| **Per-user limits** | One user running up the bill: a burst limit per minute and a daily limit |
| **Credits** (once packs launch) | AI scans nobody paid for |
| **`maxInstances: 10`** | Runaway scaling from a bug or attack |
| **Firestore rules** | Users editing their own credits or anyone else's data |
| **Budget alerts** | Surprises: you get an email before costs grow |

## How a scan works

1. The app calls `scanReceipt` with `{ image: <base64>, mimeType }`.
2. In one Firestore transaction the function checks the user's limits and credits, spends a credit if credits are required, and records a pending scan. A refused scan never reaches Gemini, so it costs nothing.
3. It calls Gemini with JSON output and thinking off, then cleans up the result.
4. If Gemini fails or finds no items, the credit is given back.
5. It returns `{ bill, aiCredits, charged }`. `bill` has the same shape the app already parses (`GeminiParsedBill`).

Errors reach the app as `FirebaseFunctionsException` with a user-friendly `message` and `details.reason`:

| `code` | `details.reason` | Meaning |
|---|---|---|
| `unauthenticated` | `signed-out` | No Firebase user |
| `invalid-argument` | `missing-image`, `image-too-large`, `bad-image`, `unsupported-type` | Bad request; nothing counted |
| `resource-exhausted` | `burst-limit`, `daily-limit` | Limit reached |
| `failed-precondition` | `no-credits` | Out of AI scans: offer a pack or a free on-device scan |
| `failed-precondition` | `no-items` | Not a receipt; credit refunded |
| `unavailable` | `scan-failed` | Gemini failed or timed out; credit refunded |
| `unavailable` | `disabled` | Scanning switched off in settings |
| `permission-denied` | `blocked` | User blocked by hand |

## Data in Firestore

| Document | Fields | Who changes it |
|---|---|---|
| `config/scanning` | `enabled` (true), `requireCredits` (false), `burstPerMinute` (10), `perDayLimit` (50) | You, in the console. Missing fields use the defaults shown. Changes apply within a minute. |
| `users/{uid}` | `aiCredits`, `blocked`, `totalScans`, `day`, `dayCount`, `minuteWindowStart`, `minuteCount` | The function; you can edit `aiCredits` or set `blocked: true` by hand |
| `users/{uid}/scans/{id}` | `status` (pending, succeeded, failed, refunded), `charged`, `itemCount`, `error`, times | The function |

The app can read its own `users/{uid}` (to show "84 AI scans left") and scans, and can't write anything.

**`requireCredits` stays `false` until scan packs are on sale**, so people on today's app version keep scanning after the switch. Turn it on in the same release that adds the pack store.

## Run it locally

Needs Node 24+ and, for the emulators, Java 25+.

```bash
cd functions
npm ci
npm test                 # unit tests, no emulator needed
npm run test:emulator    # Firestore emulator tests: credits and security rules
npm run serve            # whole backend locally, console at http://localhost:4000
```

The emulators use a demo project (`demo-splitr`), so nothing touches the real one. Scans in `serve` mode call real Gemini only if you are signed in to Google Cloud locally; the tests never call Gemini.

## One-time setup (owner only)

Do these once, in a browser. Steps that need your card or your Apple account can only be done by you.

1. **Create the project.** [Firebase console](https://console.firebase.google.com) → Add project → name it (for example `splitr-prod`). Analytics is optional.
2. **Switch to the Blaze plan** (pay as you go; no monthly fee). Then in [Google Cloud billing](https://console.cloud.google.com/billing) → Budgets & alerts, create a budget with email alerts at, for example, $5, $10 and $25 a month.
3. **Firestore:** Build → Firestore Database → Create database → production mode, location `us-central1` or `nam5`.
4. **Anonymous sign-in:** Build → Authentication → Get started → Sign-in method → Anonymous → Enable.
5. **Register the iOS app:** Project settings → Add app → iOS → bundle ID `com.splitthecheck.app`. Download `GoogleService-Info.plist`; you only need four values from it (see [Connect the app](#connect-the-app)). Nothing from it is committed.
6. **App Check:** in the [Apple Developer portal](https://developer.apple.com/account/resources/authkeys/list) → Keys → create a key with **DeviceCheck** enabled and download the `.p8` (keep it out of the repo). Then Firebase → Build → App Check → Apps → your iOS app → **DeviceCheck** → upload the `.p8` with its Key ID and your Team ID → Save. The function already requires App Check, so calls without it are refused.
7. **Vertex AI:** in [Google Cloud console](https://console.cloud.google.com/apis/library/aiplatform.googleapis.com) for the same project, enable the **Vertex AI API**. Then IAM → find the **Default compute service account** (`<number>-compute@developer.gserviceaccount.com`) → add the role **Vertex AI User**.
8. **First deploy** from your Mac:
   ```bash
   npm install -g firebase-tools
   firebase login
   firebase use --add          # pick the project, alias "default"
   firebase deploy --only functions,firestore:rules
   ```

## Connect the app

The app calls `scanReceipt` when it is built with the iOS app's Firebase settings. Copy them from `GoogleService-Info.plist`:

| Build setting | Key in `GoogleService-Info.plist` |
|---|---|
| `FIREBASE_API_KEY` | `API_KEY` |
| `FIREBASE_APP_ID` | `GOOGLE_APP_ID` |
| `FIREBASE_PROJECT_ID` | `PROJECT_ID` |
| `FIREBASE_SENDER_ID` | `GCM_SENDER_ID` |

For release builds, add them as repository **variables** (Settings → Secrets and variables → Actions → Variables); the release workflow passes them in. They identify the project and are not secrets. Without them, the app reads receipts on the phone only.

To try AI scanning from the simulator or a debug build, run the app once with the settings, copy the **App Check debug token** it prints in the Xcode console, register it in Firebase → App Check → Apps → Manage debug tokens, then:

```bash
flutter run \
  --dart-define=FIREBASE_API_KEY=... --dart-define=FIREBASE_APP_ID=... \
  --dart-define=FIREBASE_PROJECT_ID=... --dart-define=FIREBASE_SENDER_ID=... \
  --dart-define=APP_CHECK_DEBUG_TOKEN=<the token>
```

Add `--dart-define=FIREBASE_EMULATOR_HOST=localhost` to use `npm run serve` instead of the real backend.

**How the app chooses.** Each scan tries the AI scan first. If AI scanning is off for the build, refused (daily limit, no scans left, too many in a row) or fails, the receipt is read on the phone with Apple Vision instead, and the app says so above the items, with the reason. A failed or empty AI scan never uses a credit.

## Automatic deploys

After the one-time setup, [`deploy-backend.yml`](../.github/workflows/deploy-backend.yml) can deploy every backend change merged to `main`, with no stored keys (GitHub signs in to Google Cloud with Workload Identity Federation). It does nothing until these **repository variables** exist (Settings → Secrets and variables → Actions → Variables):

| Variable | Value |
|---|---|
| `FIREBASE_PROJECT_ID` | for example `splitr-prod` |
| `GCP_WORKLOAD_IDENTITY_PROVIDER` | `projects/<number>/locations/global/workloadIdentityPools/github/providers/github` |
| `GCP_DEPLOY_SERVICE_ACCOUNT` | `github-deployer@<project>.iam.gserviceaccount.com` |

Create the pool, provider and deploy account with Google's guide for [`google-github-actions/auth`](https://github.com/google-github-actions/auth#workload-identity-federation-through-a-service-account), limited to the `Saucemo1/Splitr` repository. Give the deploy account the roles **Firebase Admin**, **Cloud Functions Admin**, **Service Account User** and **Artifact Registry Administrator**. Deploys run in the `production` environment, so they wait for your approval if that environment requires it.

## Changing the model

The model is a deploy-time setting, `GEMINI_MODEL` (default `gemini-2.5-flash`). To try a cheaper one, create `functions/.env.<project-id>` with `GEMINI_MODEL=gemini-2.5-flash-lite` and deploy. Compare accuracy on about 20 real receipts first. `VERTEX_LOCATION` (default `us-central1`) works the same way.

## Costs

No fixed fee. At current size, Cloud Functions, Firestore, Auth and App Check stay within Firebase's free amounts. Gemini is billed per scan, roughly $0.0004–0.0075 a scan depending on the model.
