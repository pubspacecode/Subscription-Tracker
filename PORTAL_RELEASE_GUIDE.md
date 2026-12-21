# Subscription Tracker: remaining owner steps

Prepared 18 October 2026. Follow this order. The app ID is `com.mb.pm.subscriptiontracker` on both stores. Current version is `1.0.0`, build/version code `2`.

The code, verification server, public policy/support pages, upload-key setup, and release scripts are prepared. Store ownership, legal agreements, payment information, private API credentials, live deployment and real store transactions require your accounts. A store's final review cannot be guaranteed by automated tests.

**The locally tested builds have purchases disabled because no live verification URL has been supplied. They are QA builds. Complete the service setup below and rebuild with `scripts/build_release.sh` before submitting a monetized version.** Do not upload an arbitrary existing AAB just because it is signed.

## 1. Keep the release identity safe

1. Confirm that the package/bundle ID above belongs to you and has not already been published under another account/key.
2. A new private Android upload key was generated locally at `android/upload-keystore.jks`. Passwords and its alias are in `android/key.properties`. Both files are ignored by Git and have private file permissions. Back up both securely together. Do not regenerate this key after registering it.
3. The corresponding **public** certificate is `android/upload-certificate.pem`. This is the certificate you may supply to Play Console when it requests an upload certificate.
4. If this app already exists in Play Console, use its registered upload key instead. Recover the registered key or follow Google's upload-key-reset process; do not assume a newly generated key can update an existing app.
5. Run `flutter doctor --android-licenses`, read the outstanding SDK agreements and accept the ones you agree to. Command-line tools have already been installed; accepting agreements is an owner action.
6. Release scripts use the project-local CocoaPods 1.16.2 installation. On another machine, run `scripts/setup_cocoapods.sh` first with a supported Ruby installation.

## 2. Set up Apple identity and app record

1. Sign in to [Apple Developer](https://developer.apple.com/account/) with the account that will own the app. Confirm Developer Program membership and the correct team.
2. In **Certificates, Identifiers & Profiles → Identifiers**, find or create an explicit App ID for `com.mb.pm.subscriptiontracker`.
3. Enable **iCloud** with iCloud Documents for that App ID. Create/associate `iCloud.com.mb.pm.subscriptiontracker`. Confirm it is associated with this App ID rather than merely existing in the account.
4. In Xcode, open `ios/Runner.xcworkspace`, choose **Runner → Signing & Capabilities**, select your team and confirm automatic signing, bundle ID and the iCloud container. The source currently contains a team ID; replace it if that is not your team. Do not change the bundle ID accidentally.
5. In [App Store Connect](https://appstoreconnect.apple.com/), complete the current agreements. Under **Business** (or the account's agreements/tax/banking section), complete the Paid Apps Agreement, tax forms and bank details for subscriptions.
6. Under **Apps → + → New App**, create the iOS app record using the existing bundle ID, your primary language and an internal SKU of your choice. Record its **numeric Apple ID** from App Information; the server needs this value as `APPLE_APP_ID`.
7. Complete app category, content rights and contact details. Confirm the supported territories and trader status/verification if distributing in the EU.

Apple's current upload minimum is Xcode 26 with iOS/iPadOS 26 SDK or later; the installed environment meets it. The app now has a consistent minimum deployment target of iOS 16. [Current Apple requirements](https://developer.apple.com/news/upcoming-requirements/).

## 3. Create Apple premium products

1. Open the app in App Store Connect and go to **Monetization → Subscriptions**.
2. Create one subscription group for Premium. Monthly and yearly plans should be in the same group so users do not buy duplicate equivalent Apple subscriptions.
3. Create these **exact** product IDs:

   | Product ID | Duration |
   | --- | --- |
   | `com.mb.pm.subscriptiontracker.premium.monthly` | 1 month |
   | `com.mb.pm.subscriptiontracker.premium.yearly` | 1 year |

4. Add localized names/descriptions, pricing, availability, tax category where requested, and review screenshots. Describe the paid feature as adding more than five active subscription entries; analytics, backup and exports remain free.
5. Choose your actual prices. There is no hardcoded price in the app.
6. If you want an introductory trial, configure it here. The app no longer promises every user seven free days. The store confirms eligible offers and final terms in the purchase sheet.
7. Finish each product's required metadata so it is ready to submit. For a first subscription submission, select the subscriptions with the app version as directed by App Store Connect.

   For the hybrid offer, also create a separate **Non-Consumable** under **Monetization → In-App Purchases** (not in the subscription group):

   | Product ID | Type | Store behavior |
   | --- | --- | --- |
   | `com.mb.pm.subscriptiontracker.premium.lifetime` | Non-Consumable | One-time charge; no renewal |

   Add localization, price, review screenshot, and description, then submit it with the app version/IAP for review. This is currently iOS-only; Google Play continues to offer monthly and yearly subscriptions. The app will show the lifetime option when App Store Connect returns it, without blocking existing plans if it has not yet been approved.
8. Create sandbox tester accounts under **Users and Access → Sandbox** (or the Sandbox Testers section shown by your account).

Reference: [Apple subscription setup](https://developer.apple.com/help/app-store-connect/manage-subscriptions/offer-auto-renewable-subscriptions/).

## 4. Create Google account/app/products

1. Sign in to [Play Console](https://play.google.com/console/). Complete developer identity, public contact and any account/device verification tasks shown on its dashboard.
2. Create the app. Choose the final name, default language, app type, category and free/paid distribution deliberately. This is a free-download app with optional in-app subscriptions.
3. Set up the payments/merchant profile, tax and bank information needed to sell subscriptions. Complete the agreements shown by the account.
4. Under **Monetize with Play → Products → Subscriptions**, create the same monthly and yearly product IDs listed above.
5. Give the monthly product an auto-renewing monthly base plan and the yearly product an auto-renewing yearly base plan. Set prices and supported regions, then activate the base plans.
6. Keep one intended auto-renewing base plan per product for the first release. The app uses the store plugin's selected product/base plan; do not add multiple equivalent offers without verifying which offer the purchase sheet selects.
7. Configure introductory offers only if wanted. Test eligible and returning users. Do not describe a trial in store screenshots unless that offer is actually available and the conditions are clear.
8. Open **Settings → License testing** and add your purchase-test Google accounts. Add the same accounts as testers for the relevant testing track.
9. When uploading the first signed AAB to an internal track, complete **App integrity → App signing** and let Google manage the app-signing key. Retain your separate local upload key. Confirm the upload certificate matches `android/upload-certificate.pem`.

The project explicitly compiles/targets Android API 36 and currently packages Play Billing 8.0.0. Do not lower those values. [Target API policy](https://support.google.com/googleplay/android-developer/answer/11926878), [Billing support deadlines](https://developer.android.com/google/play/billing/deprecation-faq).

## 5. Grant the verification service Google API access

1. In [Google Cloud Console](https://console.cloud.google.com/), create/select the project you will use for verification hosting. Enable billing if required by your chosen hosting service.
2. Go to **APIs & Services → Library** and enable **Google Play Android Developer API** (Google Play Developer API).
3. Go to **IAM & Admin → Service Accounts → Create service account**. Create a dedicated runtime identity, for example `subscription-verifier`.
4. Copy that service account's email address.
5. In Play Console, open **Users and permissions → Invite new users**. Invite that email and restrict access to this app where supported. Grant the billing API permissions documented by Google: viewing financial/order/cancellation data and managing orders/subscriptions.
6. If hosting on Cloud Run, use this service account as the service's runtime identity. The code uses Application Default Credentials; a downloadable Google JSON key is not required on Cloud Run.
7. On Vercel, paste the whole service account key file into the `GOOGLE_SERVICE_ACCOUNT_JSON` environment variable (see `server/VERCEL_DEPLOY.md`). If using another host, supply its supported Google service-account credentials through a protected server-side credential mount and set `GOOGLE_APPLICATION_CREDENTIALS` to that file. Never bundle it with the Flutter app.

Google no longer requires linking a Play developer account to a Cloud project through the older API-access linking flow. Follow the current service-account instructions: [Google Play API setup](https://developers.google.com/android-publisher/getting_started/).

## 6. Create the Apple server API key

1. In App Store Connect go to **Users and Access → Integrations → In-App Purchase**. An Admin role is needed to create the key.
2. Create an In-App Purchase key and download its `.p8` private key when Apple offers it.
3. Record the **Key ID** and **Issuer ID**, and the app's numeric Apple ID from step 2.
4. Store the private key in your hosting platform's secret manager. On Google Cloud, create a Secret Manager secret named, for example, `apple-iap-key`, and upload the `.p8` content as a secret version.
5. Give only the verification runtime service account permission to access that secret version.
6. Do not put this private key, a Google credential JSON file or passwords in Flutter assets, Dart defines, public pages or Git. Only the public verification URL belongs in the app build.

The server already includes Apple's public root certificates and uses Apple's official SDK for signed-data checks and current subscription-status queries. [Apple library setup](https://github.com/apple/app-store-server-library-node).

## 7. Deploy the prepared service and public pages

**iPhone-only launch: the purchase service is not needed.** The iOS app reads Apple's signed purchase records on the device (StoreKit 2) and never calls `/verify`, so skip section 6 and the Apple variables below. You still need the public privacy, terms and support pages. The service remains required for Android purchases.

The implementation is in `server/`, with a Dockerfile and locked dependencies. It provides:

| Route | Purpose |
| --- | --- |
| `POST /verify` | Validate purchase evidence with Apple/Google and return current access/expiry |
| `GET /health` | Process health only; this does not prove store permissions or credentials work |
| `GET /privacy.html` | Public privacy policy |
| `GET /terms.html` | Public Terms of Use |
| `GET /support.html` | Public support page |

1. Read the prepared legal/support content and verify that the app name, support email (`airsharetech@gmail.com`), operator and actual data practices match your business. Update the content if the ownership/contact is different. These are publication drafts based on the code, not answers to account-specific legal questions.
2. Choose a region/host and configure HTTPS. Cloud Run can run the prepared Dockerfile. Use a supported Node 22 runtime.
3. Configure the server variables shown in `server/.env.example`: `APPLE_APP_ID`, `APPLE_KEY_ID`, `APPLE_ISSUER_ID`, `APPLE_PRIVATE_KEY_PATH`, `ALLOW_APPLE_SANDBOX` and `ALLOW_GOOGLE_TEST_PURCHASES`.
4. Mount the Apple key read-only at the path in `APPLE_PRIVATE_KEY_PATH`. Use the Google runtime identity from step 5 or a credential mount on other hosts.
5. Allow public access to the HTTP service through the host's HTTPS ingress: mobile clients must be able to submit purchase evidence and store reviewers must be able to open policy URLs. Purchase evidence is validated; there is no secret API key in the mobile app.
6. Configure the host's request limits/rate limiting and log-retention settings. Do not enable request-body logging for purchase tokens/receipts. The service has body-size limits and per-instance rate limiting; use shared/edge protection for production traffic.
7. Open all three public pages in a signed-out browser and verify they are accessible without login, geographic restrictions or editing privileges.
8. Test `GET /health`. Then test actual sandbox/license purchases as described below: a green health endpoint alone is insufficient.

One deployment option, after signing in to the Google Cloud CLI and selecting your project, is:

```bash
gcloud run deploy subscription-verifier \
  --source server \
  --region YOUR_REGION \
  --allow-unauthenticated \
  --service-account YOUR_SERVICE_ACCOUNT_EMAIL \
  --set-env-vars APPLE_APP_ID=YOUR_NUMERIC_ID,APPLE_KEY_ID=YOUR_KEY_ID,APPLE_ISSUER_ID=YOUR_ISSUER_ID,APPLE_PRIVATE_KEY_PATH=/secrets/apple-iap.p8,ALLOW_APPLE_SANDBOX=true,ALLOW_GOOGLE_TEST_PURCHASES=true \
  --set-secrets /secrets/apple-iap.p8=apple-iap-key:latest
```

Use your actual values. The Cloud Build/Cloud Run/Artifact Registry APIs and appropriate build/deployment permissions may need enabling; follow the Cloud Console prompts for your account. Sandbox/TestFlight and license-tester transactions must be enabled during testing/review. Production transactions are still checked against their production store environment.

The service verifies on demand; it does not implement webhook receivers. **Do not point Apple server notifications or Google RTDN at `/verify`.** Those optional asynchronous integrations require their own handlers if added later. This app refreshes status on resume. Offline, or when the service is unreachable, a verified plan stays active until its verified expiry plus a 3-day renewal grace; a verified lifetime purchase stays active. A successful check that reports a refund, cancellation or expiry removes access immediately.

## 8. Build the actual submission versions

1. For Android, set the live public verification URL, including `/verify` (the iOS build does not use it):

   ```bash
   export PURCHASE_VERIFICATION_URL='https://YOUR_SERVICE_HOST/verify'
   ```

2. Run the tests and release checks:

   ```bash
   flutter test
   npm test --prefix server
   scripts/build_release.sh android
   scripts/build_release.sh ios
   python3 scripts/verify_release.py --ios-app build/ios/archive/Runner.xcarchive/Products/Applications/Runner.app
   ```

   **Developer mode must be off.** Developer mode unlocks every Premium feature without a purchase and shows a red "DEV" ribbon. `scripts/build_release.sh` always builds with `DEV_MODE=false` and refuses to run if `DEV_MODE` is set. Never upload a build made with `--dart-define=DEV_MODE=true` or a debug build; if a build shows the DEV ribbon, it is not a store build.

   Run these sequentially. Use the normal release scripts after tests: do not add `--no-pub`, because Flutter must regenerate the release plugin registry. The artifact verifier expects both platform outputs; keep its report with the final artifacts.

3. Android output is `build/app/outputs/bundle/release/app-release.aab`. iOS signed archive/export output is under `build/ios/archive/` and `build/ios/ipa/`. The iOS command needs your real distribution signing/provisioning.
4. If a version/build number has already been uploaded to either store, increase the build number in `pubspec.yaml` before rebuilding. The current code uses build 2; it is not a claim that build 2 is unused in your accounts.
5. The public privacy/terms links are set in `lib/core/presentation/legal_screen.dart`. Confirm they open and that the purchase button is enabled once products load.
6. Preserve the source revision, upload-key backup and exact artifacts for the submission. Do not change dependencies/source between final tests and the upload.

## 9. Finish App Store Connect privacy and listing fields

1. Open **App Privacy** and complete answers using the SDK/data inventory in `RELEASE_READINESS_AUDIT.md` and the current implementation notes. Do not automatically select “no data collected”: ML Kit has diagnostic/installation telemetry and external services receive network metadata. The iOS app does not send purchases to your server.
2. Review exact installed SDK disclosures, whether each data type is linked to a user, its purpose and retention. Do not claim advertising/tracking if you are not doing it. Do not add an ATT prompt just because an SDK uses network requests.
3. Set the public privacy URL to `https://YOUR_SERVICE_HOST/privacy.html`, support URL to `/support.html`, and provide the Terms/EULA link `/terms.html` in the appropriate metadata. For iOS, include Apple's standard EULA link in the description if relying on that EULA.
4. Complete the age-rating questionnaire, content-rights information, copyright and export-compliance/encryption questions truthfully. Confirm current territory/trader requirements.
5. Prepare the required iPhone and iPad screenshots, subtitle, description and keywords. iPad support is enabled; do not omit iPad validation/screenshots where requested.
6. In Xcode Organizer, inspect archive privacy information and validate the signed archive. Check the app manifest plus included SDK manifests; the app's required-reason declaration covers its own sandbox-file access, not every third-party SDK's data collection.
7. Upload the signed build and resolve processing warnings. Choose the correct build and initial subscription products for the app version.

Apple references: [privacy labels](https://developer.apple.com/app-store/app-privacy-details/), [subscription disclosures](https://developer.apple.com/app-store/subscriptions/), [review guidelines](https://developer.apple.com/app-store/review/guidelines/).

## 10. Finish Play Console App content and store listing

1. Complete **Policy and programs → App content** tasks shown on your dashboard: Data safety, privacy policy, ads declaration, App access, content rating, target audience, Financial features and any additional applicable declarations.
2. There is no app login/account-registration flow. Explain that local subscription entry/imports are available without login; do not provide an invented demo password.
3. For Financial features, describe actual expense/subscription tracking. The app does not provide loans, banking connections, investments or payment processing. Select the matching options in the current questionnaire.
4. For Data safety, account for ML Kit device/installation diagnostics and the purchase evidence sent to your service, including SDK and hosting behavior. User-selected local documents and optional iCloud copies need evaluation under the form's definitions; local processing alone does not mean the entire app collects no data.
5. Enter `/privacy.html` as the public privacy URL. Confirm it is publicly viewable and identifies the app/operator/contact and actual retention/deletion behavior.
6. The app no longer declares broad photo/video/storage or exact-alarm permissions. Verify the final uploaded AAB's permissions in App bundle explorer; do not file an unnecessary justification for a permission that was removed.
7. Complete the store listing with the final name, short/full descriptions, 512×512 icon, 1024×500 feature graphic and device screenshots requested by the current console. Describe reminders as dependent on OS permission/settings, not guaranteed precise alarm delivery or automatic merchant cancellation.
8. In App bundle explorer, confirm target API 36, supported ABIs, 16 KB compatibility, version code and upload certificate. Inspect pre-launch reports for crashes/ANRs, inaccessible controls and layout problems.

References: [Data safety definitions](https://support.google.com/googleplay/android-developer/answer/10787469), [permissions policy](https://support.google.com/googleplay/android-developer/answer/16558241), [Financial features declaration](https://support.google.com/googleplay/android-developer/answer/13849271), [16 KB guidance](https://developer.android.com/guide/practices/page-sizes).

## 11. Test the store-installed builds and real devices

1. Upload Android to **Internal testing** and iOS to **TestFlight**. Install through those channels using the intended sandbox/license-test accounts, rather than relying only on a locally installed debug binary.
2. Test both paid plans, eligible/ineligible offers, cancelled purchase sheets, pending payments/Ask to Buy, restore, reinstall, expiry, cancellation with remaining paid time, grace/retry/hold, and refund/revocation.
3. Confirm backend errors do not grant access and that restoring an expired plan does not erase a different active plan. Disconnect the network and verify the documented cache/expiry behavior.
4. On physical iPhone and Android devices, grant notifications and create a same-day renewal with an alert time a few minutes ahead. Close the app and check delivery, then edit its date, deactivate it, and delete it to confirm stale requests do not fire. Repeat with permission denied and with notification settings changed outside the app.
5. Test monthly dates on the 29th–31st, leap-day yearly entries, “N days before”, custom multi-week/month intervals, and time-zone changes. Android reminders use policy-friendly inexact scheduling, so delivery may be delayed by the OS. A simulator queue test does not prove delivery while a physical device is locked or power-restricted.
6. Open the app regularly: the OS has a finite pending queue. The implementation protects next renewals and refreshes future occurrences on resume, writes, settings changes and restore. It does not promise indefinite alerts while never opening the app.
7. Test iCloud backup/restore on two physical devices with the production container, including signed-out/disabled iCloud and corrupted/missing backups. Verify images, preferences and history return, while billing access remains store-verified.
8. Check camera, photo picker, text PDFs, CSVs, unsupported/encrypted documents, chosen statement currency, mixed-currency totals, unavailable rates, iPad sharing, large text and small displays.
9. Confirm the appropriate Syncfusion Community/commercial license has been obtained for the PDF dependency. Installing the package is not proof of license entitlement.

## 12. Complete required beta testing and submit

1. For a **personal Google Play developer account created after 13 November 2023**, run a closed test with at least **12 testers opted in continuously for 14 days**. Keep genuine testing feedback and fixes. After qualifying, apply for production access and answer the readiness questions; access is not granted simply because time elapsed. [Google testing requirement](https://support.google.com/googleplay/android-developer/answer/14151465).
2. In App Store Connect, provide App Review contact information and notes explaining the free limit, premium unlock, restore, local recordkeeping, manual imports and iCloud backup. Include synthetic sample statements/receipts if useful. The app does not need a login credential for reviewers.
3. Finish each dashboard's required tasks, attach the final build/products, choose territories and release settings, and submit for review.
4. Respond to review findings using the actual submitted binary and configuration. After approval, release using your chosen manual/managed publishing option and monitor crashes, purchase verification errors and notification feedback.

## Suggested review notes

> Subscription Tracker is a personal recurring-expense recordkeeping app. Users enter subscriptions manually or review suggestions extracted from selected documents/photos. It does not connect to banks or cancel merchant subscriptions. Five active entries can be created for free; Premium permits additional entries. Analytics, local reminders, export and optional iCloud backup remain available without a Premium purchase. Store purchases are verified with the provider; Restore Purchases and store-management links are in Settings and the paywall. Notification delivery depends on OS permission, power settings and the bounded local schedule, which is refreshed when the app is opened. No app login is required.

Before pasting, verify these notes still match your final binary and store configuration.
