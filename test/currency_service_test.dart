import 'package:flutter_test/flutter_test.dart';
import 'package:subscription_tracker/core/services/currency_service.dart';

void main() {
  final service = CurrencyService();
  const usdRates = {'USD': 1.0, 'EUR': 0.8, 'INR': 80.0};

  group('CurrencyService.convert', () {
    test(
      'missing, zero, and invalid rates never silently become one to one',
      () {
        for (final rates in [
          <String, double>{},
          {'EUR': 0.0},
          {'EUR': double.nan},
        ]) {
          expect(
            () => service.convert(10, 'EUR', 'INR', rates),
            throwsStateError,
          );
        }
        expect(service.convert(10, 'EUR', 'EUR', {}), 10);
      },
    );

    test('leaves an amount unchanged in the same currency', () {
      expect(service.convert(25, 'USD', 'USD', usdRates), 25);
    });

    test('converts from the USD-based exchange-rate table', () {
      expect(service.convert(10, 'USD', 'INR', usdRates), 800);
      expect(service.convert(800, 'INR', 'USD', usdRates), 10);
      expect(service.convert(80, 'INR', 'EUR', usdRates), 0.8);
    });
  });
}
