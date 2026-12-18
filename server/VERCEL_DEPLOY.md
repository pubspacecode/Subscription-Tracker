# Deploy the purchase verifier to Vercel

The Vercel project root must be this `server/` directory. It is a separate
deployment from the Renewlia landing page and can use its own Vercel domain.
The Flutter app calls `POST /verify`; `vercel.json` routes that URL to the
Node.js Function at `/api/verify`.

## 1. Create the Vercel project

Import this repository into Vercel and set **Root Directory** to `server`.
Keep the detected Node.js runtime and deploy once to create the project. The
`server/package.json` requires Node.js 22 or newer.

## 2. Add production environment variables

In **Project → Settings → Environment Variables**, add these to the Production
environment (mark both private keys as Secrets):

| Name | Value |
| --- | --- |
| `APPLE_APP_ID` | Numeric Apple ID from App Store Connect → App Information |
| `APPLE_KEY_ID` | Key ID for the In-App Purchase key |
| `APPLE_ISSUER_ID` | Issuer ID shown in Users and Access → Integrations → In-App Purchase |
| `APPLE_PRIVATE_KEY` | Entire contents of the downloaded `.p8` file, kept server-side |
| `ALLOW_APPLE_SANDBOX` | `true` for TestFlight and App Review verification |
| `GOOGLE_SERVICE_ACCOUNT_JSON` | Entire contents of the Google Play service account key (`.json`) with Android Publisher access. Required for Android purchases |
| `ALLOW_GOOGLE_TEST_PURCHASES` | `true` while testing with Play license testers; remove before public release if you do not want test purchases accepted |

Do not name the private key `NEXT_PUBLIC_*`, put it in website JavaScript, or
commit it to the repository. Vercel encrypts environment-variable values at
rest; redeploy after changing them so the new function deployment receives
the values.

## 3. Deploy and verify routes

Redeploy from Vercel. Confirm:

- `https://YOUR_VERCEL_DOMAIN/health` returns `{"ok":true}`.
- `https://YOUR_VERCEL_DOMAIN/privacy.html`, `/terms.html`, and `/support.html`
  open without signing in.
- `POST https://YOUR_VERCEL_DOMAIN/verify` accepts requests. A request without
  valid StoreKit evidence should not grant Premium; validate the live flow with
  a TestFlight sandbox purchase and restore.

The health route confirms only that the function is running. The app's verify
URL is the HTTPS URL ending in `/verify`, not `/api/verify` (the rewrite keeps
the app's existing endpoint path).

## 4. Build iOS with the deployed URL

From the repository root, set the URL and run the release build:

```bash
export PURCHASE_VERIFICATION_URL='https://YOUR_VERCEL_DOMAIN/verify'
scripts/build_release.sh ios
```

Upload the resulting IPA to App Store Connect/TestFlight and test purchase,
restore, and rejected/expired purchases with a Sandbox tester. Every new build
must include the URL; changing the Vercel environment alone does not change an
already-built app.
