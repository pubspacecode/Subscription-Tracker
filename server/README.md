# Purchase verification service

Node 22 service using Apple's App Store Server Library and Google's Android Publisher SDK. Dependencies are locked. Tests cover entitlement states, malformed requests, error redaction and forged Apple signatures.

```bash
npm ci
npm test
npm start
```

Configure credentials using [.env.example](.env.example) and follow the [portal guide](../PORTAL_RELEASE_GUIDE.md). Live credentials and store transactions require owner setup.

`POST /verify` accepts:

```json
{
  "productId": "com.mb.pm.subscriptiontracker.premium.monthly",
  "packageName": "com.mb.pm.subscriptiontracker",
  "source": "google_play",
  "verificationData": "STORE_PURCHASE_TOKEN_OR_APPLE_SIGNED_DATA"
}
```

Sources are `google_play` or `app_store`. The server never grants access from client price/expiry claims. Google status comes from `subscriptionsv2.get`; eligible initial subscriptions are acknowledged after validation. Apple signed data is checked against bundled Apple public roots, then current status and signed transaction/renewal information are verified. The iOS 16+ app uses StoreKit 2. Unsigned legacy receipt lookup hints are rejected; an original transaction ID alone cannot prove ownership.

Recurring products return `active`, `productId`, and ISO-8601 `expiresAt`. The iOS-only lifetime non-consumable returns an active product without an expiry; Apple transaction information is re-fetched and its signed data verified on each server check so refunds/revocations remove access. Google cancellation retains paid access until expiry; pending/hold/paused/expired states grant no access. Apple grace, retry and revocation states are distinguished. Provider failures return errors, never invented access.

The app refreshes each product on resume. Expired restored products cannot erase another active plan. Cached access lasts at most 24 hours after verification and never past expiry. The app has no user accounts; purchase evidence is a sensitive bearer credential. If account-linked paid services are added, implement authenticated ownership binding and token deduplication for those accounts.

There is no purchase database or webhook route. The service does not persist evidence or log request bodies. Deploy behind HTTPS and shared/edge rate protection. Its per-instance limiter is only an additional defense. Use least-privilege credentials and configure hosting log retention consistently with the published policy.

Public routes `/privacy.html`, `/terms.html`, `/support.html` are supplied for metadata and in-app links. `/health` proves only process health, not valid store credentials or permissions. Validate actual products through TestFlight and Play-installed builds.
