import 'package:flutter_test/flutter_test.dart';
import 'package:subscription_tracker/core/config/dev_mode.dart';

void main() {
  test('developer mode is off under flutter test unless requested', () {
    expect(
      DevMode.enabled,
      const String.fromEnvironment('DEV_MODE') == 'true',
    );
  });
}
