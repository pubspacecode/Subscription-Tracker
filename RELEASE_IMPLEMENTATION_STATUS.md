# Release implementation status

Updated 18 October 2026. This supersedes the original audit's completion state. Existing user changes were preserved. No store upload/publication was performed.

## Completed

- Android compile/target API pinned to 36; resolved Play Billing 8.0.0. Removed unnecessary media/storage, camera and exact-alarm permission declarations. Camera hardware is optional and file/photo selection uses system pickers.
- Replaced debug release signing with private upload signing. Generated an ignored private key and exported its public certificate. Production build script requires a live verification URL.
- Replaced dynamic icon construction with static references so standard release tree shaking works. Added code-defined launcher/store icons and a notification small icon.
- Aligned app/project/Pods to minimum iOS 16; migrated scene lifecycle/plugin registration; added an app privacy manifest for sandbox-file metadata access. SDK manifests still need archive review.
- Installed checksum-verified Android command-line tools and project-local CocoaPods 1.16.2. Outstanding SDK agreement acceptance remains an owner action.
- Rebuilt reminders around calendar occurrences, original month-end/leap anchors, per-occurrence offsets, stable IDs, payload routing, global capacity, serialized replacement, active-record filtering and lifecycle/time-zone refresh.
- Corrected iOS permission results and contextual first-save permission requests, denied-permission feedback and settings error handling.
- Added tests for dates, offsets, daily/weekly/custom intervals, DST gaps/repeated hours, several time zones, queue capacity, edits/deactivation, concurrent refresh, and scheduler failure/recovery.
- Made the paywall scrollable with large text, removed unconditional trial promises, fixed platform management links, added legal links and restoration in Settings. Premium feature copy matches entry-limit enforcement.
- Replaced permanent local premium claims with verified expiry, per-product caches and bounded offline freshness. Prepared a deployable store verifier; purchases remain disabled until its live URL is supplied.
- Centralized entry-limit checks, including imports/reactivation. Awaited saves; preserved old prices through detached edits; refreshed details after edits; labeled generated billing history as estimates.
- Added complete backup validation, durable rollback/recovery, preferences/history/image backup, private purchase-data exclusion, temporary-file cleanup and post-restore reminder/settings refresh.
- Stored images durably, clarified local/cloud deletion, preserved store access on local record deletion, and reset in-memory preferences.
- Added statement-currency confirmation, removed financial-content logs, bounded import size and surfaced parsing failures.
- Added exchange-rate timeout/cache fallback and guards against silent 1:1 conversions; normalized analytics/calendar/export totals and valid USD history snapshots; added attribution and iPad sharing anchors. Removed remote font fetching.
- Prepared public legal/support pages, server deployment files, release scripts and the detailed owner/portal guide.

## Verification

- **76 Flutter tests passed**: recurrence/date boundaries, DST, reminder offsets/capacity, scheduler concurrency and failures, persistence/rollback, purchase expiry, pricing, currency handling and small-screen/large-text layouts.
- **21 Node server tests passed**: entitlement lifecycle interpretation, HTTP validation/limits and rejection of malformed/forged Apple signed evidence. Live Apple/Google API access still requires owner credentials and real sandbox transactions.
- **Native iOS simulator smoke test passed**: cold launch, navigation, real pending-notification requests, payloads/unique IDs, deactivation and clearing. Simulator scheduling is not proof of physical-device alert delivery.
- Repeated the native smoke test after the final source changes: **1 integration test passed**. Captured and visually checked the running Settings layout at `build/qa/ios-settings.png`.
- Static analysis passed with **zero errors and warnings**; 165 informational style/deprecation findings remain.
- Standard Android release **AAB and APK built successfully**, using private upload signing. AAB signature verified; target API 36 and Billing 8.0.0 confirmed. All eight packaged 64-bit native libraries passed ELF 16 KB alignment checks; APK passed `zipalign -c -P 16`.
- **iOS release device app built successfully without codesigning**, using Xcode 26.3/iOS SDK 26.2, minimum iOS 16. Distribution signing and an exported IPA require the owner's Apple team/profiles.
- Artifact checks confirmed removed restricted permissions, packaged app privacy manifest, scene configuration and release identity. Machine-readable evidence is generated at `build/release-verification.json` by `scripts/verify_release.py`.
- These are **QA builds with purchases disabled**: no live `PURCHASE_VERIFICATION_URL` was configured. Deploy/configure the service and rebuild using `scripts/build_release.sh` for submission. No real store transaction, production iCloud round-trip, physical-device delivery or store review has been represented as tested.

## Owner-dependent completion

### Subsequent launch experience update

Added a two-second themed splash, three benefit-led first-run onboarding slides, persistent skip/completion, and Settings → Welcome tour. Native launch backgrounds now match the dark theme. Notification navigation waits until launch/onboarding completes. The expanded Flutter suite passes **81 tests**, including timing, completion/error recovery, returning launches and small-screen layouts at 2× text size. The updated native iOS launch/navigation/notification integration test also passed; the onboarding screen was visually checked on the simulator. Regenerate submission artifacts from the final source using the portal guide; older local artifacts may predate these UI changes.

Follow [PORTAL_RELEASE_GUIDE.md](PORTAL_RELEASE_GUIDE.md): store identities/agreements, payment details, product prices/activation, API credentials, verification hosting, final build configuration/signing, SDK agreements, Syncfusion license entitlement, real purchase/iCloud/device checks, listings/privacy forms, mandatory beta testing and review submission.

Automated fixes address known code/configuration policy conflicts; they cannot certify account declarations or guarantee review approval. The bounded notification queue cannot promise indefinite delivery without reopening or precise Android delivery under every OS power restriction.
