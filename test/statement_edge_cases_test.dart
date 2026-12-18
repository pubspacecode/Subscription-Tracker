import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:subscription_tracker/core/database/hive_service.dart';
import 'package:subscription_tracker/features/subscriptions/application/statement_parser_service.dart';
import 'package:subscription_tracker/features/subscriptions/data/service_model.dart';
import 'package:subscription_tracker/features/subscriptions/data/service_repository.dart';

/// Unusual or broken files must never crash the import or invent
/// subscriptions.
void main() {
  late Directory tempDirectory;
  late StatementParserService parser;

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp('edges_');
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

  test('empty and whitespace-only text read as no transactions', () {
    expect(parser.parseText(''), isEmpty);
    expect(parser.parseText('   \n\n\t  '), isEmpty);
    expect(parser.analyzeRecurrence(const []), isEmpty);
  });

  test('a spreadsheet with only a header, or no rows, reads as empty', () {
    expect(parser.parseSpreadsheetRows(const []), isEmpty);
    expect(
      parser.parseSpreadsheetRows(const [
        ['Date', 'Description', 'Amount'],
      ]),
      isEmpty,
    );
  });

  test('ragged rows, blank cells and junk values are skipped safely', () {
    final rows = parser.parseSpreadsheetRows(const [
      ['Date', 'Description', 'Amount'],
      ['05/01/2026'],
      ['', '', ''],
      ['not a date', 'NETFLIX', 'abc'],
      ['05/02/2026', 'NETFLIX.COM', '15.49', 'extra', 'cells'],
      ['05/03/2026', 'NETFLIX.COM'],
    ]);
    expect(rows, hasLength(1));
    expect(rows.single.amount, 15.49);
  });

  test('prose without dates and amounts reads as no transactions', () {
    expect(
      parser.parseText(
        'Dear customer,\nThank you for banking with us.\nKind regards',
      ),
      isEmpty,
    );
  });

  test('salary and refunds never become subscriptions', () {
    final found = parser.analyzeRecurrence(
      parser.parseText('''
25/01/2026 ACME LTD SALARY +3,200.00
25/02/2026 ACME LTD SALARY +3,200.00
25/03/2026 ACME LTD SALARY +3,200.00
03/01/2026 NETFLIX REFUND +15.49
03/02/2026 NETFLIX REFUND +15.49
03/03/2026 NETFLIX REFUND +15.49
10/01/2026 COFFEE HOUSE -4.20
'''),
    );
    expect(found, isEmpty);
  });

  test('one payment of an unknown merchant is not a subscription', () {
    final found = parser.analyzeRecurrence(
      parser.parseText('''
02/01/2026 BOB'S HARDWARE 48.20
09/01/2026 CITY PARKING 6.00
'''),
    );
    expect(found, isEmpty);
  });

  test('a very long statement is read without trouble', () {
    final buffer = StringBuffer();
    for (var month = 1; month <= 12; month++) {
      for (var day = 1; day <= 28; day++) {
        buffer.writeln(
          '${day.toString().padLeft(2, '0')}/${month.toString().padLeft(2, '0')}/2026 SHOP $day$month ${(day * 1.37).toStringAsFixed(2)}',
        );
      }
      buffer.writeln(
        '15/${month.toString().padLeft(2, '0')}/2026 SPOTIFY 11.99',
      );
    }
    final stopwatch = Stopwatch()..start();
    final found = parser.analyzeRecurrence(parser.parseText('$buffer'));
    stopwatch.stop();
    expect(found.map((s) => s.name), contains('Spotify'));
    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 5)));
  });
}
