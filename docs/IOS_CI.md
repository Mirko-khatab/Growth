# iOS builds on GitHub Actions

Workflow: `.github/workflows/ios.yml`. It runs on every push to `main` that touches `app/`, or by hand
(GitHub → **Actions** → **iOS build** → **Run workflow**). The app is built against `https://growth.mirkokawa.dev`.

## What you get

| Output | Needs | Install how |
|---|---|---|
| `Growth-unsigned-ipa` artifact | nothing | [Sideloadly](https://sideloadly.io) or AltStore signs it with your free Apple ID (expires every 7 days) |
| `Growth-signed-ipa` + TestFlight upload | Apple Developer Program ($99/yr) + the secrets below | TestFlight app on any iPhone, then App Store |

Download artifacts from the finished run's page (bottom, **Artifacts**).

## Turning on signed builds / TestFlight

No Mac needed: everything below works from Windows (Git Bash has openssl).

1. **App ID** — developer.apple.com → Certificates, IDs & Profiles → Identifiers → `+` → App ID
   `app.growth`, enable **Sign in with Apple**.
2. **Distribution certificate**
   ```bash
   openssl genrsa -out dist.key 2048
   openssl req -new -key dist.key -out dist.csr -subj "/emailAddress=you@example.com/CN=Growth/C=IQ"
   ```
   Upload `dist.csr` at Certificates → `+` → **Apple Distribution**, download `distribution.cer`, then:
   ```bash
   openssl x509 -inform DER -in distribution.cer -out dist.pem
   openssl pkcs12 -export -legacy -inkey dist.key -in dist.pem -out dist.p12   # choose a password
   ```
3. **Provisioning profile** — Profiles → `+` → **App Store Connect** → app `app.growth` → the certificate above → download `.mobileprovision`.
4. **App Store Connect** — appstoreconnect.apple.com → Apps → `+` → New App with bundle id `app.growth`.
5. **API key** (for the upload) — App Store Connect → Users and Access → Integrations → App Store Connect API →
   `+` (role **App Manager**) → download `AuthKey_XXXX.p8`, note the **Key ID** and **Issuer ID**.
6. **GitHub secrets** — repo → Settings → Secrets and variables → Actions → New repository secret:

   | Secret | Value |
   |---|---|
   | `IOS_DIST_CERT_P12_BASE64` | `base64 -w0 dist.p12` |
   | `IOS_DIST_CERT_PASSWORD` | password from step 2 |
   | `IOS_PROFILE_BASE64` | `base64 -w0 Growth.mobileprovision` |
   | `APPLE_TEAM_ID` | Membership page → Team ID |
   | `ASC_KEY_ID` | Key ID |
   | `ASC_ISSUER_ID` | Issuer ID |
   | `ASC_KEY_P8_BASE64` | `base64 -w0 AuthKey_XXXX.p8` |

   (On Windows, run `base64` in Git Bash.)

The next run builds a signed IPA and uploads it; it appears in TestFlight after Apple's processing (~10–30 min).
Each run uses the run number as the build number, so uploads never collide. Bump `version:` in
`app/pubspec.yaml` for a new App Store version.

## Server

The API runs on the VPS behind nginx + PM2 (`growth-api`, port 3020). To update it after pushing:
```bash
ssh -p 222 admin@38.54.13.87 'bash ~/growth/deploy/deploy.sh'
```
