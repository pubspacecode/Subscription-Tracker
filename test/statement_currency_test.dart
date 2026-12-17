import 'package:flutter_test/flutter_test.dart';
import 'package:subscription_tracker/features/settings/data/currency_provider.dart';
import 'package:subscription_tracker/features/subscriptions/application/statement_formats.dart';

void main() {
  final codes = {for (final currency in supportedCurrencies) currency.code};

  String? detect(String text, String preferred, [List<List<String>>? rows]) =>
      StatementCurrency.detect(
        [
          ...StatementCurrency.markersIn(text),
          if (rows != null) ...StatementCurrency.columnValues(rows),
        ],
        preferredCode: preferred,
        supportedCodes: codes,
      );

  test('unmarked statements fall back to the user\'s currency', () {
    expect(detect('02/01/2026 NETFLIX 15.49\n02/02/2026 NETFLIX 15.49', 'INR'),
        isNull);
  });

  test('a clearly marked foreign currency is used', () {
    expect(detect('02/01/2026 NETFLIX €12,99\n02/02/2026 SPOTIFY €10,99', 'INR'),
        'EUR');
    expect(detect('2026/01/10 NETFLIX 1,490円', 'USD'), 'JPY');
    expect(detect('05/01/26 NETFLIX ₹649.00', 'USD'), 'INR');
    expect(detect('01/02/2026 NETFLIX 15.49 USD', 'GBP'), 'USD');
  });

  test('shared symbols resolve to the user\'s own currency', () {
    expect(detect('01/02/2026 NETFLIX \$15.49', 'AUD'), 'AUD');
    expect(detect('01/02/2026 NETFLIX \$15.49', 'INR'), 'USD');
    expect(detect('01.02.2026 SPOTIFY 109,00 kr', 'NOK'), 'NOK');
    expect(detect('2026/01/10 NETFLIX ¥1,490', 'CNY'), 'CNY');
  });

  test('mixed currencies with no clear majority give no answer', () {
    expect(detect('NETFLIX €12,99\nSPOTIFY £10.99\nHULU \$7.99', 'INR'),
        isNull);
  });

  test('a currency column in a spreadsheet is used', () {
    expect(
      detect('', 'INR', [
        ['Date', 'Description', 'Amount', 'Currency'],
        ['2026-01-02', 'NETFLIX', '-15.49', 'SGD'],
        ['2026-02-02', 'NETFLIX', '-15.49', 'SGD'],
      ]),
      'SGD',
    );
  });
}
