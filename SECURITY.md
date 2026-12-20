# Security

## Reporting a vulnerability

Please do not open a public issue. Report it privately through GitHub: **Security → Report a vulnerability** on this repository. You will get a reply within a few days.

## Secrets

- The app holds no AI key. AI scans go through the `scanReceipt` Cloud Function, which calls Gemini on Vertex AI with the project's own service account and accepts only signed-in calls from the genuine app (App Check). See [docs/backend.md](docs/backend.md).
- The Firebase settings passed at build time (`FIREBASE_API_KEY` and others) identify the project; they are not secrets.
- Release signing uses GitHub environment secrets (see [docs/ci-cd.md](docs/ci-cd.md)). `.p8`, `.p12`, `.mobileprovision`, `.env` and `secrets.json` files are blocked by `.gitignore`.
- Revoke any Gemini API key that was shipped in an earlier build: a key compiled into an app binary can be extracted by anyone who downloads the app.

If a secret is ever committed: revoke it first, then remove it from history.
