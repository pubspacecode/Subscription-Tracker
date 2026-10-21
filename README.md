# Subscription Tracker

Flutter app for local subscription records, renewal calendars, reminders, spending insights, statement/photo imports, CSV/PDF export and optional iCloud backup. Five active entries are free; optional store subscriptions permit additional entries.

## Release documents

- [Current implementation and verification](RELEASE_IMPLEMENTATION_STATUS.md)
- [Step-by-step owner/portal guide](PORTAL_RELEASE_GUIDE.md)
- [Historical audit](RELEASE_READINESS_AUDIT.md)

## Development

Validated with Flutter 3.41.2/Dart 3.11, Android API 36, Play Billing 8 and Xcode 26.3/iOS SDK 26.2. Minimum Android API is 26; minimum iOS is 16.

```bash
flutter pub get
flutter test
npm ci --prefix server
npm test --prefix server
flutter run
```

Native iOS smoke test on a dedicated test simulator:

```bash
PATH="$PWD/.release-tools/bin:$PATH" flutter test integration_test/release_smoke_test.dart -d SIMULATOR_ID
PATH="$PWD/.release-tools/bin:$PATH" flutter build ios --debug --config-only --target lib/main.dart
```

The smoke test replaces pending notifications and uses silent provisional authorization. Run it on a test installation, not a personal reminder schedule. The second command restores Xcode's normal app entry point after Flutter's integration-test launcher; run it even if the test fails, before launching from `ios/Runner.xcworkspace`.

On a cold launch, the themed splash stays visible for two seconds. The three-page welcome tour appears until completed or skipped, and can be reopened from **Settings → Welcome tour**. Completion is saved locally; notification taps wait until launch/onboarding finishes. Reopening from the background does not repeat the splash.

## Submission builds

For a local iPhone installation that can reopen from the Home Screen, open `ios/Runner.xcworkspace`, select the **Runner Device** scheme and your iPhone, then Run once. Its Run action uses Release with the debugger disabled. Flutter debug builds require a launch through Xcode/Flutter on iOS and cannot reopen independently. The **Runner** scheme remains available for development debugging. Reinstall over the existing app to retain local records; deleting the app removes its local data. Store submission still requires the live configuration below.

Back up the ignored upload keystore and signing properties. On a fresh machine, restore the registered upload key or run `python3 scripts/create_upload_key.py` once before first release. Use `scripts/setup_cocoapods.sh` for project-local CocoaPods if needed.

```bash
export PURCHASE_VERIFICATION_URL='https://YOUR_LIVE_HOST/verify'
scripts/build_release.sh android
scripts/build_release.sh ios
```

The script requires a real HTTPS verifier URL. Normal development builds without that URL disable new purchases. Store private keys belong only on the server. See [server setup](server/README.md).

## Reminder behavior

Renewals use calendar dates, preserve month-end/leap anchors and recalculate reminder offsets for every occurrence. Pending queues are bounded globally (60 iOS, 450 Android), prioritizing each subscription's next renewal. The app replenishes one-shot requests on resume, edits, setting changes and restore.

OS permissions, queue limits and power settings affect delivery. Android delivery is inexact. Open the app regularly to refresh future requests; indefinite delivery without ever reopening is not promised. Real-device delivery and live store transactions remain owner acceptance checks.
