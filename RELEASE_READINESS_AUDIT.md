# App Store and Google Play release audit

> Historical baseline. Implementation changed on 18 October 2026. Use [current status](RELEASE_IMPLEMENTATION_STATUS.md) and the [owner portal guide](PORTAL_RELEASE_GUIDE.md). Unchecked boxes below describe the original findings, not current completion.

Audited: 16–17 October 2026 (Asia/Kolkata). Scope: current working tree, including uncommitted changes.

**Verdict: not ready to submit.** Store billing exists, but entitlement handling, paywall disclosures, permissions, signing, and data reliability need work. Store-console completion cannot be established from repository files. Items below marked “verify” are not claims that the console setup is missing.

This is an audit, not an implementation change. No store submission, purchase, account change, or publication was performed.

## Verification performed

- Flutter 3.41.2 / Dart 3.11.0 installed.
- Xcode reports 26.3; installed iOS SDK is 26.2.
- Android configuration resolves compile/target SDK 36, NDK 28.2.13676358, AGP 8.11.1, Java 17, minimum Android API 26.
- Locked `in_app_purchase_android` 0.5.0 declares Play Billing 8.0.0. An older cached package uses Billing 7, but it is not the resolved package: do not flag that old cache as a project blocker.
- `flutter test --reporter expanded`: **23 tests passed** across six files.
- `flutter analyze`: **201 findings**, warnings/information, with no analyzer errors observed. Deprecations and unused imports are not independently store rejection blockers.
- Standard Android release AAB and unsigned iOS release build checks both failed on non-constant `IconData` / icon tree shaking. Follow-up checks using `--no-tree-shake-icons` are recorded below.
- App icon inspected visually: iOS marketing icon is still the default Flutter logo.
- The unsigned iOS release build **passed with `--no-tree-shake-icons`** (104.0 MB app). The built app declares `MinimumOSVersion = 13.0`, confirming deployment-target inconsistency is present in the artifact.
- The Android follow-up emitted a new AAB but Flutter **reported failure at native-symbol stripping validation**. Installed Flutter source returns this failure when Android command-line tools are missing, as they are here; this is not evidence that Gradle actually failed to strip the libraries. Treat it as an unsuccessful release check, not an approved upload artifact.
- Packaged arm64-v8a and x86_64 shared libraries in that AAB have ELF load alignment of at least 16 KB, including Flutter and ML Kit. This passes the static ELF alignment check only; generated APK alignment and device execution still need validation. The 32-bit ML Kit binaries use 4 KB alignment; the cited Play compatibility requirement concerns 64-bit devices.
- `flutter doctor -v` reports missing Android SDK command-line tools and unknown Android license status; installed CocoaPods 1.13.0 is older than Flutter's recommended 1.16.2.
- No signed archive, TestFlight install, Play track install, real purchase, real iCloud restore, or physical-device QA was performed.

## A. Code and configuration work

Unchecked boxes are pending work, including verification where explicitly stated. Priority: P0 = submission/monetization blocker; P1 = fix before public launch; P2 = polish or hardening.

### A0. Standard release build failure — P0

- [ ] Decide whether to replace dynamic `IconData` with statically referenced icons or explicitly adopt `--no-tree-shake-icons` in the documented release process. The flag is a supported workaround, with a larger bundled icon font; it does not require rewriting the UI just to publish.
- [ ] Build both release artifacts successfully using that chosen process.

Both `flutter build appbundle --release` and `flutter build ios --release --no-codesign` failed with the same tree-shaking error in `subscription_icon.dart:46`, `categories_screen.dart:194`, `lists_screen.dart:197`, and `service_model.dart:28`.

- [ ] Install the missing Android SDK Command-line Tools and review/accept required SDK licenses, then repeat the release AAB check. Flutter's installed `gradle.dart:_isAabStrippedOfDebugSymbols` returns false immediately when these tools are unavailable. The AAB already contains the `libflutter.so.sym` metadata this validator looks for, so the observed message is consistent with a tooling-validation failure, rather than proof of unstripped binaries.
- [ ] Update CocoaPods in the development environment as appropriate and revalidate dependency integration. Its old version is a warning; the iOS workaround build nevertheless succeeded.

### A1. Android release signing — P0

- [ ] Replace `signingConfigs.getByName("debug")` in `android/app/build.gradle.kts` with a release upload-key configuration.
- [ ] Generate or recover the intended upload keystore; keep it and passwords outside version control, with a secure recovery copy.
- [ ] Enable/verify Play App Signing and upload certificate registration in Play Console.
- [ ] Build and inspect a signed AAB and confirm package ID, version code, certificate, and target API before uploading.

The existing package ID is `com.mb.pm.subscriptiontracker`. Confirm ownership before first release; do not change it casually after publication. Ignoring keystores and `key.properties` is already configured.

### A2. Premium entitlement lifecycle — P0 if monetizing at launch

Evidence: `lib/features/paywall/data/premium_service.dart`.

- [ ] Replace “premium product ID exists in Hive” as the source of truth with validated current entitlement state.
- [ ] Validate transactions before granting access. A trusted backend or managed billing service is recommended; secure platform transaction validation is also an architectural consideration. A custom backend itself is not a blanket store requirement.
- [ ] Track expiry, renewal, grace period, billing retry/account hold, refunds, revocations, and plan changes. Cancellation should normally retain access until the paid period ends; expiration/refund/revocation must update access appropriately.
- [ ] Refresh entitlements on startup/resume and after restore, including an explicit policy for offline access. Current startup only queries products; it does not reconcile the cached entitlement.
- [ ] Handle purchase pending/cancelled/error states, disable duplicate taps while a transaction is in progress, catch purchase exceptions, and report restore outcomes.
- [ ] Make completion/acknowledgement reliable and idempotent after validation, including retries after connectivity loss.
- [ ] If using server notifications, configure Apple App Store Server Notifications and Google RTDN/Developer API access and test the full lifecycle.
- [ ] Preserve or re-fetch purchased access after “Delete All Data”; this currently clears the entitlement cache along with settings without notifying the premium service.

Current behavior grants access for a purchased/restored product ID and never removes it when the subscription expires or is refunded. It also trusts the local cache. Google documents verification and purchase-state handling in its [billing security guidance](https://developer.android.com/google/play/billing/security); Apple describes subscription status handling in its [subscription guide](https://developer.apple.com/app-store/subscriptions/).

### A3. Paywall, trials, cancellation, and feature promises — P0/P1

Evidence: `lib/features/paywall/presentation/paywall_screen.dart`, `add_subscription_screen.dart`, `detected_subscriptions_screen.dart`.

- [ ] Add working Privacy Policy and Terms of Use/EULA links on the paywall and in Settings. None were found in the app.
- [ ] Replace unconditional “Try Premium free for 7 days” and “Start 7-Day Free Trial” with store offer/eligibility-aware copy. Returning subscribers and users without an eligible offer must see the actual purchase terms.
- [ ] Configure real trial offers in both stores if a seven-day trial is part of the launch. The displayed text does not create a store trial.
- [ ] Use platform-appropriate subscription management links. Current Android UI opens Apple's subscription-management page.
- [ ] Make renewal, price, duration, charge timing, and cancellation wording match the selected platform/product/offer. Avoid applying Apple's timing wording indiscriminately to Google subscriptions.
- [ ] Decide exactly what premium unlocks and enforce it consistently. The paywall advertises advanced analytics, backup, and export, but premium checks were only found around the add-subscription limit.
- [ ] Fix the five-active-subscription limit for imported subscriptions. Detected entries are passed as a non-null temporary `subscription`; the limit checks only `widget.subscription == null`, although the save path correctly recognizes objects not in Hive as new.
- [ ] Apply the same policy when reactivating inactive entries, restoring backups, or adding through future entry points. Prefer centralized entitlement/limit enforcement.
- [ ] Test the fixed-height paywall Column on small phones, landscape, split view, and large text; it is not scrollable.
- [ ] Keep Restore Purchases reachable and useful for returning subscribers, including on devices where the free-tier limit has not yet been reached.

Apple requires subscription terms and policy links in the app and metadata: [auto-renewable subscriptions](https://developer.apple.com/app-store/subscriptions/). Google prohibits misleading trial/subscription offers and requires a cancellation method: [subscription policy](https://support.google.com/googleplay/android-developer/answer/9900533).

### A4. Android permissions and device eligibility — P0/P1

Evidence: `android/app/src/main/AndroidManifest.xml`, `statement_parser_service.dart:pickAndParseFile`, `add_subscription_screen.dart:_pickImage`.

- [ ] Remove unnecessary `USE_EXACT_ALARM` and `SCHEDULE_EXACT_ALARM` declarations unless deliberately implementing a justified exact-alarm feature. The current scheduler uses `inexactAllowWhileIdle`.
- [ ] Remove broad `READ_MEDIA_IMAGES` / `READ_MEDIA_VIDEO` permissions for individual icon/receipt selection; use the system picker. No video feature was found.
- [ ] Remove unnecessary legacy storage permissions after checking picker behavior on supported older Android versions.
- [ ] Remove storage/photo permission checks before the system PDF/CSV file picker. The current code requests `Permission.storage` when photo access is absent; this can block file imports on modern Android, where that permission no longer provides the desired access.
- [ ] Fix gallery selection similarly; selected-file access should not depend on a broad storage grant.
- [ ] Inspect the final merged release manifest after dependency changes, including SDK-added permissions, camera features, and Billing permission.
- [ ] Mark the camera feature optional if all core functionality should work without a camera; verify Google Play's supported-device filtering.

Google restricts broad photo/video access when pickers suffice, and restricts `USE_EXACT_ALARM` to eligible core use cases. These are concrete policy-review risks, not cosmetic cleanup: [permissions policy](https://support.google.com/googleplay/android-developer/answer/16558241).

### A5. iOS permissions and deployment settings — P1

- [ ] Remove the cross-platform storage-permission gate from file imports. `!kIsWeb` currently includes iOS, despite the comment saying Android.
- [ ] Configure `permission_handler` iOS build macros for any permissions retained in the code. The Podfile does not enable `PERMISSION_CAMERA` or `PERMISSION_PHOTOS`; the plugin defaults them to disabled. Alternatively use picker APIs without redundant preflight requests where appropriate.
- [ ] Fix the Guide screen's scan entry point on iOS. `GuideScreen._scanDocument` calls the Android-only document scanner without a platform fallback; the installed plugin's iOS handler returns `FlutterMethodNotImplemented` for scanning. `SubscriptionSelectionScreen` already has a camera/gallery fallback that can be shared.
- [ ] Test camera/gallery/file selection from a clean install, denied access, limited-photo access, and permission changes in Settings.
- [ ] Align minimum deployment settings: Podfile says iOS 16, Pods are overridden to iOS 14, and Xcode project settings include iOS 13. Choose and verify the actual supported minimum against native SDK requirements and the final built app.
- [ ] Resolve or schedule the UIScene lifecycle migration warning emitted by the iOS build; validate against the SDK/OS used for submission.

Camera and photo usage descriptions already exist. Macro setup is described by the [permission_handler maintainers](https://pub.dev/packages/permission_handler).

### A6. Reminder correctness and reliability — P1

Evidence: `lib/core/notifications/notification_service.dart`, `notification_settings_provider.dart`, `lib/main.dart`.

- [ ] Fix permission return logic: `(androidGranted ?? true) || (iOSGranted ?? false)` returns true on iOS even when permission is denied, because the Android result is null.
- [ ] Make first-use permission state understandable. Renewal notifications default to enabled, but initialization deliberately does not request access; simply adding a subscription does not prompt. The first permission request must be reachable in context and reflect actual OS authorization.
- [ ] Budget notifications across the entire app on iOS. One non-daily/non-weekly usage reminder currently schedules 64 notifications, consuming the platform's pending-notification capacity and risking eviction of renewal reminders. The [plugin documentation](https://pub.dev/packages/flutter_local_notifications) documents the iOS 64-pending-request limit.
- [ ] Support sustained reminders for custom recurrence frequencies. A renewal frequency other than 1 gets a single non-repeating notification and depends on reopening/rescheduling the app for later cycles.
- [ ] Validate monthly/yearly matching with reminder offsets across varying month lengths, leap years, month-end renewals, and daylight saving changes. Matching only the reminder's calendar day can drift from “N days before renewal.”
- [ ] Filter inactive subscriptions when settings trigger `rescheduleAll`; the settings provider supplies all undeleted records, and this method does not filter inactive entries itself.
- [ ] Reconcile time zone changes on app resume; initialization currently sets the zone once.
- [ ] Make notification IDs stable and collision-safe across records/occurrences, particularly the arithmetic usage-ID ranges.
- [ ] Handle notification taps and cold-start launches with a useful destination; the response callback is currently empty.
- [ ] Add an appropriate Android notification small icon rather than relying on a colored launcher icon.
- [ ] Verify Android reboot, app update, battery restrictions/Doze, permission denial, and notification timing on real devices. Inexact scheduling must not be advertised as guaranteed exact delivery.

### A7. iCloud backup, restore, deletion, and image durability — P1

Evidence: `lib/core/icloud/icloud_backup_service.dart`, `icloud_backup_screen.dart`, `data_settings_screen.dart`, subscription image handling.

- [ ] Validate the complete backup schema/version and deserialize every record before clearing existing data. Restore currently clears four boxes first, then converts/writes records one by one; an invalid record can leave the user with lost/partial data.
- [ ] Add rollback/staging or an equivalent safe restore strategy; protect against interruptions and malformed/incompatible backups.
- [ ] Cancel stale reminders and reschedule restored subscriptions immediately after restore. Current restore writes Hive directly and performs neither.
- [ ] Include spend history and relevant user preferences in backups, or accurately disclose their exclusion. Current backup contains subscriptions, lists, categories, and payment methods, despite claiming all Hive data.
- [ ] Store user-selected/camera images in durable app storage. Current subscriptions save picker paths directly, which can point to temporary files.
- [ ] Back up image bytes/assets and restore their references; backing up only absolute `imagePath` values cannot transfer images reliably to another device.
- [ ] Clarify “Delete All Data”: it clears local boxes, but does not remove iCloud backups or image/export/temp files. Provide a cloud-backup deletion path or clearly distinguish local deletion and explain how cloud copies are removed.
- [ ] Reset/invalidate in-memory Riverpod settings after deleting data and reconcile premium state. Current providers can retain stale values while Hive is cleared.
- [ ] Ensure temporary plaintext backup files are removed in failure paths, not just successful uploads/downloads.
- [ ] Test two-device restore, iCloud signed out/disabled, no backup, network interruption, invalid backup, and existing-data replacement using the production entitlement.

### A8. Spending/import accuracy and persistence — P1

- [ ] Preserve or explicitly ask for statement currency. `DetectedSubscription` has no currency; detected entries are displayed as dollars and created with `currency: 'USD'` regardless of source.
- [ ] Distinguish unsupported/encrypted/scanned PDFs, parse errors, permission denial, user cancellation, and genuinely no recurring charges. Several parser paths swallow errors and return an empty list, which the UI labels “No recurring subscriptions found.”
- [ ] Fix PDF monthly-spend summaries for mixed currencies and custom/daily recurrence. `ExportService` sums native-currency amounts and only adjusts weekly/yearly cycles.
- [ ] Fix spend-history snapshots for multiple currencies: `SpendHistoryService.record` sums normalized amounts without converting their currencies or recording a common currency basis.
- [ ] Avoid silently using a 1:1 rate when exchange rates are unavailable. `CurrencyService.convert` defaults missing currencies to 1.0; screens can show incorrect converted totals while rates load or fail. Show unavailable/estimated/stale state and use valid cached rates deliberately.
- [ ] Add exchange-rate request timeout and intentional handling of non-200 responses, rate limits, and stale caches.
- [ ] Await add/update persistence and scheduling before reporting success and popping the screen. `_saveSubscription` calls repository methods without awaiting; failed writes/scheduling can become unhandled errors after success UI.
- [ ] Verify price-change history. Editing mutates the Hive-held object before `updateSubscription` reads `existing`, so the old amount comparison may no longer detect a change. Billing History also generates dates and uses the current amount for past entries; label estimates clearly or use actual price history.
- [ ] Test invalid/huge import files, unusual locale formats, duplicate imports, zero/negative amounts, and upper bounds on recurrence inputs. Avoid UI stalls from synchronous large PDF/file processing.
- [ ] Remove/gate logs containing PDF excerpts, transaction descriptions, amounts, and file paths before release. `debugPrint` is not an automatic production-data redaction mechanism.

### A9. Branding, licensing, and offline operation — P1/P2

- [ ] Replace default Flutter launcher/marketing icons with final branded assets; verify all sizes, opaque iOS marketing icon, and Android adaptive icon presentation.
- [ ] Finalize launch appearance and application display name for both platforms.
- [ ] Add exchange-rate attribution on screens using these rates, or switch to a plan/provider with appropriate terms. The current open endpoint [requires attribution](https://www.exchangerate-api.com/docs/free); no attribution UI was found.
- [ ] Confirm a valid Syncfusion Community or commercial license for the PDF package. A separate runtime license-key registration is not required for current Flutter packages, but license entitlement still is: [package license](https://pub.dev/packages/syncfusion_flutter_pdf/license), [licensing overview](https://help.syncfusion.com/flutter/licensing/overview).
- [ ] Review third-party notices and expose an appropriate licenses/about view.
- [ ] Bundle the Inter fonts used by `google_fonts`, or deliberately validate fallback behavior on a fresh offline install; no font assets are declared. Review remote-font requests as part of the privacy inventory.
- [ ] Prevent store/network initialization failure from blocking the whole app. `main` awaits Hive, notification scheduling, and store initialization before `runApp`, with no top-level recovery UI.
- [ ] Verify support email opens on both platforms; current `canLaunchUrl(mailto)` preflight has no user-visible fallback and platform query configuration needs review.
- [ ] Add the eventual store URLs to sharing text (polish; not a submission blocker).
- [ ] Clean warnings/deprecations, document setup/release commands, and preserve a known source revision for the submitted binary. CI is useful, not a store requirement.

## B. Manual Apple Developer / App Store Connect work

Status of these account-owned items is **unverified**, not proven missing.

- [ ] Active Apple Developer Program enrollment, correct legal entity/individual identity, and appropriate access for the uploader.
- [ ] Accept current agreements; complete paid-app agreement, tax, banking, and contact information for premium sales.
- [ ] Confirm ownership/registration of `com.mb.pm.subscriptiontracker`; verify the configured team is yours.
- [ ] Register/associate `iCloud.com.mb.pm.subscriptiontracker`, enable iCloud Documents on the App ID, and verify distribution provisioning includes the proper iCloud entitlements. Test development and production behavior separately.
- [ ] Create the app record and confirm bundle ID, SKU, primary language, category, territories, price, and release method.
- [ ] Create one appropriate subscription group with monthly/yearly products matching `com.mb.pm.subscriptiontracker.premium.monthly` and `.yearly`, or deliberately update the code to the chosen IDs.
- [ ] Set duration, localized product names/descriptions, prices, availability, introductory offers/eligibility, and required subscription review screenshots. Submit initial subscriptions with the app as required by App Store Connect.
- [ ] Configure sandbox testers and verify purchases/restores through TestFlight or an appropriate sandbox environment.
- [ ] Publish a stable public privacy-policy URL, Terms/EULA, and a functioning support page/URL. Ensure store metadata and in-app links refer to the same policy and operator.
- [ ] Complete App Privacy answers from a real data/SDK inventory, including optional imports, purchases, iCloud, remote requests, diagnostics, retention, and deletion behavior.
- [ ] Review the archive's aggregated privacy report/manifests and required-reason APIs; fix missing SDK manifests/reasons where applicable. No app-owned `PrivacyInfo.xcprivacy` was found, but several dependencies do supply manifests. Absence of an app-owned file alone is not proof of noncompliance: verify the final archive. [Apple privacy manifests](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files).
- [ ] Complete updated age-rating questionnaire, content rights, copyright, export-compliance/encryption answers, and advertising/tracking declarations based on actual behavior.
- [ ] Verify trader status and required contact details if distributing in the EU; review any territory-specific obligations shown in the account.
- [ ] Prepare accurate name/subtitle/description/keywords and screenshots for required supported device sizes. iPad is enabled (`TARGETED_DEVICE_FAMILY = 1,2`), so validate iPad layouts and required screenshots rather than assuming iPhone-only support.
- [ ] Supply App Review contact and notes explaining subscription limits, trial eligibility, restore, local-only tracking, scanning/imports, and iCloud backup. Supply synthetic sample documents/instructions that exercise imports without exposing real bank data. No app login was found, so a demo login is not currently necessary.
- [ ] Increment build/version appropriately, create a signed distribution archive, validate it, upload, inspect processing warnings, and install via TestFlight.
- [ ] Attach the correct build and subscriptions, complete review fields, submit, address feedback, then release using the selected release method.

Apple currently requires Xcode 26+ and iOS/iPadOS 26 SDK+ for uploads. Installed SDK tooling meets that minimum in principle; a successful validated archive is still needed. Current deployment-target and age-rating rules should also be checked in the console: [Apple requirements](https://developer.apple.com/news/upcoming-requirements/). Use [App Privacy guidance](https://developer.apple.com/app-store/app-privacy-details/) and [review guidelines](https://developer.apple.com/app-store/review/guidelines/) when completing the submission.

## C. Manual Google Play Console work

Status of these account-owned items is **unverified**, not proven missing.

- [ ] Active developer account, identity/contact verification, organization verification if applicable, and required device verification for the account.
- [ ] Create the app under the final package ID; choose app name, default language, app type, category/tags, countries, and free/paid distribution deliberately.
- [ ] Set up merchant/payments profile, tax/bank information, and required agreements for in-app subscriptions.
- [ ] Enable/verify Play App Signing and upload the correctly signed AAB with a new version code.
- [ ] Create monthly/yearly subscription products matching code, configure and activate appropriate base plans, prices, regions, and eligible trial offers. Verify the application actually selects the intended base plan/offer token through the plugin.
- [ ] Add license testers and track testers; test purchases using Play-installed builds with the correct Google accounts.
- [ ] Complete the main store listing: app name, short/full descriptions, high-resolution 512×512 icon, 1024×500 feature graphic, required device screenshots, support contact, and privacy-policy URL. Use the current console's asset validation for each supported form factor.
- [ ] Complete Data safety, ads declaration, App access, content rating, target audience/content, Financial features declaration, and any other applicable App content tasks. This app is an expense tracker; describe its actual financial features without claiming bank connectivity, lending, investment, or payment services it does not provide.
- [ ] Remove unnecessary restricted permissions before submission; if any remain, complete the applicable declarations with a valid justification and evidence.
- [ ] Verify API 36+ in the final AAB. The installed Flutter SDK currently resolves to 36, which meets the current new-app target requirement: [target API policy](https://support.google.com/googleplay/android-developer/answer/11926878).
- [ ] Confirm the final packaged Play Billing version remains supported after dependency resolution. Current locked plugin declares Billing 8.0.0, which meets the present requirement; Billing 7 reached its normal new-app/update deadline on 31 August 2026. [Billing deadlines](https://developer.android.com/google/play/billing/deprecation-faq).
- [ ] Inspect every packaged native library for 16 KB compatibility and install on a 16 KB device/emulator. Flutter/ML Kit native code makes this relevant even though the app code is Dart. Modern AGP/NDK are helpful but do not prove third-party binaries are compatible. Current Android guidance describes compatibility and a 1 February 2027 update enforcement date; verify the actual console's requirements for this new release. [16 KB guidance](https://developer.android.com/guide/practices/page-sizes).
- [ ] Run internal testing and inspect pre-launch reports, crashes/ANRs, accessibility/layout warnings, permissions, device compatibility, and policy status.
- [ ] If the account is a personal account created after 13 November 2023, complete a closed test with at least **12 testers opted in continuously for 14 days**, then apply for production access and provide testing feedback/readiness answers. Meeting the elapsed time alone does not automatically grant production access. [Testing requirement](https://support.google.com/googleplay/android-developer/answer/14151465).
- [ ] Complete release notes, countries, app-content tasks, production-access approval where applicable, review submission, and controlled rollout/managed publishing settings.

All published developers must complete the applicable [Financial features declaration](https://support.google.com/googleplay/android-developer/answer/13849271). Use Google's [review preparation checklist](https://support.google.com/googleplay/android-developer/answer/9859455) to confirm account-specific pending fields.

## D. Privacy inventory to resolve before filling store forms

Do not automatically select “no data collected” merely because subscriptions are stored locally.

| Data or component | Observed behavior / verification needed |
| --- | --- |
| Subscription names, amounts, notes, payment labels/last four digits | Stored locally in Hive; confirm retention, backup participation, deletion, and disclosures. Full card processing was not found. |
| Imported PDF/CSV and camera/gallery images | Local parsing/OCR paths exist; remove financial-content logs, check temporary-file lifetime, and verify selected SDK behavior. |
| iCloud | User-initiated JSON backup includes subscription/payment metadata; disclose that local deletion does not currently delete cloud copies. |
| ML Kit | On-device processing does not imply zero SDK telemetry. Google documents diagnostics/usage and installation-related data; assess exact installed SDK versions and features. |
| Exchange rates | HTTPS requests to `open.er-api.com`; provider receives ordinary request/network metadata. Review provider policy, attribution, caching, and outage behavior. |
| Google Fonts | Runtime font fetching may occur without bundled assets; verify network behavior or bundle fonts. |
| Store purchases | Apple/Google handle billing; app caches an entitlement product ID. Any future verification backend adds data flows that must be disclosed. |
| Logs, export/share, backups | Review production logs, shared files, OS backups, temporary files, and any future diagnostics service. |

SDK references: [ML Kit Android disclosures](https://developers.google.com/ml-kit/android-data-disclosure), [ML Kit iOS disclosures](https://developers.google.com/ml-kit/ios-data-disclosure). These are inputs to the store answers, not a completed privacy classification for this app.

No app account creation/authentication flow was found. In-app account deletion and Sign in with Apple are therefore not currently established blockers. Reassess if accounts/social login are added. Likewise, local notifications do not by themselves require an APNs push server. Do not introduce tracking consent prompts unless actual tracking makes them applicable.

## E. Release acceptance testing

These checks are not covered by the current 23 unit/scheduling/parser tests. No UI/integration-test suite was found.

- [ ] Clean installation, cold start, upgrade with existing Hive data, offline start, unavailable store, interrupted network, and no corrupted-data blank screen.
- [ ] Add/edit/delete/deactivate/reactivate; duplicates; manual, scanned, and imported creation; free-tier limits at every entry point; restart persistence.
- [ ] Daily/weekly/monthly/yearly/custom recurrence, end-of-month/leap-day dates, trial tracking, reminder offsets, time zone/DST changes, and past renewal dates.
- [ ] Mixed-currency dashboard/calendar/analytics/history/export, rates loading/absent/stale, source currency confirmation on imports.
- [ ] Camera/gallery/file permissions denied/restricted/limited; picker cancellation; unsupported/encrypted/image-only PDFs; large files; repeated imports; ML model unavailable/download failure.
- [ ] Premium trial eligible/ineligible, monthly/yearly purchase, user cancellation, pending purchase/Ask to Buy, failed payment, duplicate tap, restore, reinstall/new device, expiration, refund/revocation, grace/retry, upgrade/downgrade, and offline access.
- [ ] iCloud signed out/Drive disabled, backup and two-device restore, incompatible/corrupt backup, failure midway through restore, durable images, notification refresh after restore.
- [ ] Delete local data while premium, then restore purchases; verify provider/UI refresh and cloud-copy messaging.
- [ ] iPhone and iPad share sheets. Export currently calls `Share.shareXFiles` without `sharePositionOrigin`; fix iPad popover anchoring. The installed share_plus documentation explicitly requires this parameter on iPad and warns of failure/crash without it. Check Settings sharing as well. Verify PDF international glyphs and many-row pagination.
- [ ] Small/large screens, iPad landscape/split view, keyboard overlap, large text, VoiceOver/TalkBack, contrast, touch targets, and paywall overflow.
- [ ] Android minimum supported API, API 33+ permission changes, API 36 behavior, emulator with 16 KB pages, reboot, battery restrictions, and at least one physical Android device.
- [ ] iOS actual chosen minimum and current iOS, physical camera/OCR/notifications/iCloud, TestFlight distribution, and production entitlements.
- [ ] Final signed AAB/IPA installed from test distribution; store prices/offers/links/policy URLs/assets match the binary.

## F. Suggested execution order

1. Decide launch premium scope, pricing/trial policy, branding, supported iOS minimum, and release territories. In parallel, verify developer accounts and begin any mandatory Play testing prerequisites.
2. Fix release build blockers and signing; then permissions, billing validation/lifecycle, paywall/legal links, and premium-limit enforcement.
3. Fix reminder, restore/data safety, image persistence, and monetary-calculation issues; add targeted regression coverage for these behaviors.
4. Publish support/privacy/terms pages; complete SDK/data inventory, licensing, and store declarations.
5. Configure store products and validate real sandbox/TestFlight/Play purchases and cloud behavior.
6. Produce branded store assets, complete device QA, then create immutable versioned release artifacts from the reviewed source revision.
7. Validate uploads, finish console tasks/test requirements, submit for review, and release after approval.

## Release build results

1. `flutter build appbundle --release`: failed in about 173 seconds at `compileFlutterBuildRelease`, due to non-constant `IconData` and icon tree shaking.
2. `flutter build ios --release --no-codesign`: failed at Flutter asset packaging with the same icon tree-shaking problem. Native dependency deprecation warnings were also emitted; those are not the cause of this failure.
3. `flutter build ios --release --no-codesign --no-tree-shake-icons`: **passed**, Xcode build about 175 seconds, output `build/ios/iphoneos/Runner.app` (104.0 MB). It is unsigned and not an App Store distribution archive. Final app minimum iOS is 13.0.
4. `flutter build appbundle --release --no-tree-shake-icons`: **reported failure** after about 181 seconds: “Release app bundle failed to strip debug symbols from native libraries.” A newly generated roughly 71.8 MB AAB exists, but the command did not pass. Final merged manifest declares API 36, Billing permission, and Billing 8.0.0. Static ELF alignment passes for all packaged 64-bit shared libraries; runtime/installed APK checks remain outstanding.
5. `flutter doctor -v`: Android command-line tools missing, Android license status unknown, and CocoaPods 1.13.0 reported out of date (1.16.2 recommended). Inspection of installed Flutter source confirms its AAB validator returns failure when command-line tools are unavailable; the AAB contains Flutter symbol metadata. Install the tools and rerun to establish a clean result.

Build logs were captured under `/tmp/subscription-release-android.txt`, `/tmp/subscription-release-ios.txt`, and the corresponding `-fallback.txt` files. Unit-test output is `/tmp/subscription-release-tests.txt`.
