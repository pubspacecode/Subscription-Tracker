import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:subscription_tracker/core/database/hive_service.dart';
import 'package:subscription_tracker/features/subscriptions/application/statement_parser_service.dart';
import 'package:subscription_tracker/features/subscriptions/data/service_model.dart';
import 'package:subscription_tracker/features/subscriptions/data/service_repository.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';

/// Statement layouts from different countries and banks. Each must be read
/// into transactions and turned into the subscriptions a person would see.
void main() {
  late Directory tempDirectory;
  late StatementParserService parser;

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp('worldwide_');
    Hive.init(tempDirectory.path);
    Hive.registerAdapter(ServiceModelAdapter());
    final services = await Hive.openBox<ServiceModel>('services');
    await Hive.openBox(HiveService.settingsBoxName);
    parser = StatementParserService(ServiceRepository(services));
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  List<DetectedSubscription> detect(String text) =>
      parser.analyzeRecurrence(parser.parseText(text));

  DetectedSubscription named(List<DetectedSubscription> found, String name) =>
      found.singleWhere((subscription) => subscription.name == name);

  test('US card statement with month-first dates', () {
    final text = '''
01/02/2026 NETFLIX.COM 866-579-7172 CA 15.49
01/05/2026 SPOTIFY USA 11.99
01/09/2026 WHOLEFDS MKT 10234 84.10
02/02/2026 NETFLIX.COM 866-579-7172 CA 15.49
02/05/2026 SPOTIFY USA 11.99
02/11/2026 WHOLEFDS MKT 10234 61.42
03/02/2026 NETFLIX.COM 866-579-7172 CA 15.49
03/05/2026 SPOTIFY USA 11.99
''';
    expect(parser.parseText(text).first.date, DateTime(2026, 1, 2));
    final found = detect(text);
    expect(found.map((s) => s.name), unorderedEquals(['Netflix', 'Spotify']));
    final netflix = named(found, 'Netflix');
    expect(netflix.amount, 15.49);
    expect(netflix.billingCycle, BillingCycle.monthly);
    expect(netflix.frequencyCount, 3);
    expect(netflix.nextDate, DateTime(2026, 4, 2));
  });

  test('European day-first dates are chosen when both readings are valid', () {
    final found = detect('''
01.02.2026 SPOTIFY AB 10,99
01.03.2026 SPOTIFY AB 10,99
01.04.2026 SPOTIFY AB 10,99
''');
    expect(found.single.billingCycle, BillingCycle.monthly);
    expect(found.single.lastPaymentDate, DateTime(2026, 4, 1));
  });

  test('German dotted dates and comma decimals', () {
    final found = detect('''
02.01.2026 Lastschrift NETFLIX INTERNATIONAL B.V. 12,99
05.01.2026 Kartenzahlung REWE SAGT DANKE 45,20
02.02.2026 Lastschrift NETFLIX INTERNATIONAL B.V. 12,99
02.03.2026 Lastschrift NETFLIX INTERNATIONAL B.V. 12,99
''');
    expect(found.single.name, 'Netflix');
    expect(found.single.amount, 12.99);
  });

  test('Indian statement with value date, UPI descriptor and lakh balance', () {
    final transactions = parser.parseText('''
05/01/26 05/01/26 UPI-NETFLIX-NETFLIXUPI@HDFCBANK-HDFC0000001-600512345678 649.00 1,24,350.00
05/02/26 05/02/26 UPI-NETFLIX-NETFLIXUPI@HDFCBANK-HDFC0000001-603612345678 649.00 1,23,701.00
07/02/26 07/02/26 NEFT CR-ACME CORP-SALARY 85,000.00 2,08,701.00
05/03/26 05/03/26 UPI-NETFLIX-NETFLIXUPI@HDFCBANK-HDFC0000001-606412345678 649.00 2,08,052.00
''');
    expect(transactions, hasLength(4));
    expect(transactions.where((t) => t.isCredit).single.amount, 85000);
    final found = parser.analyzeRecurrence(transactions);
    expect(found.single.name, 'Netflix');
    expect(found.single.amount, 649);
    expect(found.single.frequencyCount, 3);
  });

  test('newest-first statement uses the running balance for direction', () {
    final transactions = parser.parseText('''
15/03/2026 SPOTIFY 9.99 990.01
01/03/2026 REFUND FROM SHOP 100.00 1,000.00
15/02/2026 SPOTIFY 9.99 900.00
15/01/2026 SPOTIFY 9.99 909.99
''');
    expect(
      transactions.where((t) => t.isCredit).map((t) => t.description),
      ['REFUND FROM SHOP'],
    );
    expect(parser.analyzeRecurrence(transactions).single.name, 'Spotify');
  });

  test('Japanese year-first dates, katakana merchant and yen', () {
    final found = detect('''
2026/01/10 ネットフリックス 1,490
2026/02/10 ネットフリックス 1,490
2026/03/10 ネットフリックス 1,490
''');
    expect(found.single.name, 'Netflix');
    expect(found.single.amount, 1490);
  });

  test('Korean dates and won', () {
    final found = detect('''
2026. 01. 15. 넷플릭스 17,000원
2026. 02. 15. 넷플릭스 17,000원
2026. 03. 15. 넷플릭스 17,000원
''');
    expect(found.single.name, 'Netflix');
    expect(found.single.amount, 17000);
  });

  test('Cyrillic merchant names', () {
    final found = detect('''
05.01.2026 ЯНДЕКС ПЛЮС 399,00
05.02.2026 ЯНДЕКС ПЛЮС 399,00
05.03.2026 ЯНДЕКС ПЛЮС 399,00
''');
    expect(found.single.name, 'Yandex Plus');
    expect(found.single.amount, 399);
  });

  test('French space-grouped thousands', () {
    final found = detect('''
03/01/2026 PRLV SEPA CANAL+ 1 029,90
03/02/2026 PRLV SEPA CANAL+ 1 029,90
03/03/2026 PRLV SEPA CANAL+ 1 029,90
''');
    expect(found.single.name, 'Canal+');
    expect(found.single.amount, 1029.90);
  });

  test('card statement dates without a year take it from the period', () {
    final transactions = parser.parseText('''
Statement period Nov 20, 2025 - Feb 19, 2026
Nov 27 HULU 877-8244858 CA 17.99
Dec 27 HULU 877-8244858 CA 17.99
Jan 27 HULU 877-8244858 CA 17.99
''');
    expect(transactions.map((t) => t.date), [
      DateTime(2025, 11, 27),
      DateTime(2025, 12, 27),
      DateTime(2026, 1, 27),
    ]);
    expect(parser.analyzeRecurrence(transactions).single.name, 'Hulu');
  });

  test('a single statement suggests known services as possible', () {
    final found = detect('''
03/01/2026 NETFLIX.COM 15.49
03/05/2026 SPOTIFY P1A2B3C4 11.99
03/07/2026 SHELL OIL 57444 42.10
03/09/2026 APPLE.COM/BILL 2.99
03/12/2026 GYM MEMBERSHIP DIRECT DEBIT 35.00
''');
    expect(
      found.map((s) => s.name),
      unorderedEquals(['Netflix', 'Spotify', 'Gym Membership']),
    );
    expect(found.every((s) => s.isPossible), isTrue);
  });

  test('payment processor references that change every month', () {
    final found = detect('''
15/01/2026 PAYPAL *SPOTIFYAB 4029357733 9.99
15/02/2026 PAYPAL *SPOTIFYCD 4029357733 9.99
15/03/2026 PAYPAL *SPOTIFYEF 4029357733 9.99
''');
    expect(found.single.name, 'Spotify');
    expect(found.single.frequencyCount, 3);
    expect(found.single.isPossible, isFalse);
  });

  test('a skipped month does not break the series', () {
    final found = detect('''
10/01/2026 DISNEY PLUS 8.99
10/02/2026 DISNEY PLUS 8.99
10/04/2026 DISNEY PLUS 8.99
10/05/2026 DISNEY PLUS 8.99
''');
    expect(found.single.name, 'Disney+');
    expect(found.single.frequencyCount, 4);
  });

  test('salary, transfers and weekly shopping are not subscriptions', () {
    expect(
      detect('''
28/01/2026 SALARY ACME CORP 3,200.00
03/01/2026 TESCO STORES 3120 41.20
10/01/2026 TESCO STORES 3120 38.90
17/01/2026 TESCO STORES 3120 52.11
24/01/2026 TESCO STORES 3120 47.65
28/02/2026 SALARY ACME CORP 3,200.00
28/03/2026 SALARY ACME CORP 3,200.00
'''),
      isEmpty,
    );
  });

  test('quarterly, weekly and yearly cycles', () {
    final quarterly = detect('''
01/01/2026 ADOBE QUARTERLY 59.97
01/04/2026 ADOBE QUARTERLY 59.97
01/07/2026 ADOBE QUARTERLY 59.97
''').single;
    expect(quarterly.billingCycle, BillingCycle.monthly);
    expect(quarterly.recurrenceFrequency, 3);
    expect(quarterly.nextDate, DateTime(2026, 10, 1));

    final weekly = detect('''
02/01/2026 THE TIMES DIGITAL 4.50
09/01/2026 THE TIMES DIGITAL 4.50
16/01/2026 THE TIMES DIGITAL 4.50
23/01/2026 THE TIMES DIGITAL 4.50
''').single;
    expect(weekly.billingCycle, BillingCycle.weekly);
    expect(weekly.recurrenceFrequency, 1);

    final yearly = detect('''
14/03/2024 AMAZON PRIME 139.00
14/03/2025 AMAZON PRIME 139.00
''').single;
    expect(yearly.billingCycle, BillingCycle.yearly);
    expect(yearly.nextDate, DateTime(2026, 3, 14));
  });

  test('a price rise keeps the series and reports the new price', () {
    final found = detect('''
12/01/2026 YOUTUBEPREMIUM 13.99
12/02/2026 YOUTUBEPREMIUM 13.99
12/03/2026 YOUTUBEPREMIUM 18.99
''');
    expect(found.single.name, 'YouTube Premium');
    expect(found.single.amount, 18.99);
    expect(found.single.frequencyCount, 3);
  });

  test('month-end renewals stay at month end', () {
    final found = detect('''
31/01/2026 CLOUD STORAGE CO MONTHLY 2.99
28/02/2026 CLOUD STORAGE CO MONTHLY 2.99
31/03/2026 CLOUD STORAGE CO MONTHLY 2.99
''');
    expect(found.single.nextDate, DateTime(2026, 4, 30));
  });

  test('card statement: repayments are money in', () {
    final transactions = parser.parseText('''
01/10/2026 NETFLIX.COM 15.49
01/15/2026 PAYMENT RECEIVED -500.00
02/10/2026 NETFLIX.COM 15.49
02/15/2026 PAYMENT RECEIVED -500.00
03/10/2026 NETFLIX.COM 15.49
03/12/2026 GROCERY MART 82.40
''');
    expect(
      transactions.where((t) => t.isCredit).map((t) => t.amount),
      [500.0, 500.0],
    );
    expect(parser.analyzeRecurrence(transactions).single.name, 'Netflix');
  });

  test('spreadsheet with a preamble, signed amounts and an ID column', () {
    final transactions = parser.parseSpreadsheetRows([
      ['Account holder', 'J. Doe'],
      ['Statement date', '31/03/2026'],
      [],
      ['Transaction ID', 'Date', 'Description', 'Amount', 'Balance'],
      ['TX1', '2026-01-02', 'NETFLIX.COM', '-15.49', '1000.00'],
      ['TX2', '2026-01-28', 'SALARY ACME', '3200.00', '4200.00'],
      ['TX3', '2026-02-02', 'NETFLIX.COM', '-15.49', '4184.51'],
      ['TX4', '2026-02-28', 'SALARY ACME', '3200.00', '7384.51'],
      ['TX5', '2026-03-02', 'NETFLIX.COM', '-15.49', '7369.02'],
      ['TX6', '2026-03-28', 'SALARY ACME', '3200.00', '10569.02'],
    ]);
    expect(transactions, hasLength(6));
    expect(transactions.first.description, 'NETFLIX.COM');
    expect(transactions.where((t) => t.isCredit), hasLength(3));
    expect(parser.analyzeRecurrence(transactions).single.name, 'Netflix');
  });

  test('spreadsheet in German with Soll/Haben columns', () {
    final transactions = parser.parseSpreadsheetRows([
      ['Buchungstag', 'Verwendungszweck', 'Soll', 'Haben'],
      ['02.01.2026', 'SPOTIFY AB', '10,99', ''],
      ['15.01.2026', 'Gehalt ACME GmbH', '', '2.500,00'],
      ['02.02.2026', 'SPOTIFY AB', '10,99', ''],
    ]);
    expect(transactions, hasLength(3));
    expect(transactions[1].isCredit, isTrue);
    expect(transactions[1].amount, 2500);
    expect(parser.analyzeRecurrence(transactions).single.name, 'Spotify');
  });

  test('spreadsheet with a Dr/Cr indicator column', () {
    final transactions = parser.parseSpreadsheetRows([
      ['Date', 'Particulars', 'Amount', 'Dr/Cr'],
      ['10/01/2026', 'GOOGLE *Google One', '130.00', 'DR'],
      ['12/01/2026', 'Interest', '40.00', 'CR'],
      ['10/02/2026', 'GOOGLE *Google One', '130.00', 'DR'],
    ]);
    expect(transactions.map((t) => t.isCredit), [false, true, false]);
  });
}
