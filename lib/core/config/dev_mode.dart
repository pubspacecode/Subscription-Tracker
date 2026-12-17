import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Developer mode unlocks every Premium feature without a purchase, for
/// testing on your own devices.
///
/// - Debug builds (`flutter run`): on by default, except under
///   `flutter test`, where Premium limits are what is being tested.
/// - Any build with `--dart-define=DEV_MODE=true`: on.
/// - `--dart-define=DEV_MODE=false`: off, even in debug.
///
/// Store builds must never have it on. `scripts/build_release.sh` always
/// passes `DEV_MODE=false` and refuses to run if `DEV_MODE` is set.
abstract final class DevMode {
  static const String _flag = String.fromEnvironment('DEV_MODE');

  static bool get enabled => switch (_flag.toLowerCase()) {
    'true' || '1' || 'yes' => true,
    'false' || '0' || 'no' => false,
    _ => kDebugMode && !_runningTests,
  };

  static final bool _runningTests =
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  /// Marks every screen with a "DEV" corner ribbon so a dev-mode build can
  /// never be mistaken for a store build.
  static Widget wrap(Widget child) => enabled
      ? Banner(
          message: 'DEV',
          location: BannerLocation.topEnd,
          color: const Color(0xFFE5484D),
          child: child,
        )
      : child;
}
