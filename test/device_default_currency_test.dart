import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subscription_tracker/features/settings/data/currency_provider.dart';

void main() {
  group('deviceDefaultCurrency', () {
    test('uses the currency implied by the device region', () {
      expect(deviceDefaultCurrency(const Locale('en', 'IN')).code, 'INR');
      expect(deviceDefaultCurrency(const Locale('en', 'GB')).code, 'GBP');
      expect(deviceDefaultCurrency(const Locale('en', 'US')).code, 'USD');
    });

    test('falls back safely when the locale currency is unsupported', () {
      expect(deviceDefaultCurrency(const Locale('en', 'AQ')).code, 'USD');
    });
  });
}
