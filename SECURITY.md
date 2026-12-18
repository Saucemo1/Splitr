# Security

## Reporting a vulnerability

Please do not open a public issue. Report it privately through GitHub: **Security → Report a vulnerability** on this repository. You will get a reply within a few days.

## Secrets

- The Gemini API key is passed at build time with `--dart-define=GEMINI_API_KEY=...` and is never committed.
- Release signing uses GitHub environment secrets (see [docs/ci-cd.md](docs/ci-cd.md)). `.p8`, `.p12`, `.mobileprovision`, `.env` and `secrets.json` files are blocked by `.gitignore`.
- A key compiled into an app binary can be extracted by anyone who downloads the app. The long-term fix is to call Gemini from a backend (for example Firebase AI Logic with App Check) so no key ships in the app.

If a secret is ever committed: revoke it first, then remove it from history.
