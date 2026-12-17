import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:subscription_tracker/core/database/hive_service.dart';
import 'package:subscription_tracker/features/subscriptions/application/statement_parser_service.dart';
import 'package:subscription_tracker/features/subscriptions/data/service_model.dart';
import 'package:subscription_tracker/features/subscriptions/data/service_repository.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

void main() {
  late Directory tempDirectory;
  late Box<ServiceModel> services;
  late StatementParserService parser;

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'subscription_tracker_tests_',
    );
    Hive.init(tempDirectory.path);
    Hive.registerAdapter(ServiceModelAdapter());
    services = await Hive.openBox<ServiceModel>('services');
    // ServiceRepository filters the catalog by the market saved in settings.
    await Hive.openBox(HiveService.settingsBoxName);
    parser = StatementParserService(ServiceRepository(services));
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  test('parses date, description, and amount blocks from statement text', () {
    final transactions = parser.parseText('''
01/01/2026
Netflix.com
\$15.99
01/02/2026
Spotify
\$9.99
''');

    expect(transactions, hasLength(2));
    expect(transactions.first.description, 'Netflix.com');
    expect(transactions.first.amount, 15.99);
  });

  test('parses common single-row PDF statement tables', () {
    final transactions = parser.parseText('''
Date Description Amount Balance
10/01/2026 NETFLIX.COM 15.99 1200.01
10/02/2026 NETFLIX.COM 15.99 1184.02
10/03/2026 NETFLIX.COM 15.99 1168.03
''');

    expect(transactions, hasLength(3));
    expect(transactions.first.description, 'NETFLIX.COM');
    expect(transactions.first.amount, 15.99);
    expect(parser.analyzeRecurrence(transactions), hasLength(1));
  });

  test(
    'parses currency, thousands separators and comma decimals in PDF rows',
    () {
      final transactions = parser.parseText('''
01/01/2026 Adobe Creative Cloud ₹1,299.00
01/02/2026 Adobe Creative Cloud €19,99
''');

      expect(transactions, hasLength(2));
      expect(transactions.first.amount, 1299.00);
      expect(transactions.last.amount, 19.99);
    },
  );

  test('normalizes two-digit statement years and month-first dates', () {
    final transactions = parser.parseText('''
14 Jun 26 NETFLIX.COM 499.00
Jul 14, 26 NETFLIX.COM 499.00
''');

    expect(transactions, hasLength(2));
    expect(transactions.first.date, DateTime(2026, 6, 14));
    expect(transactions.last.date, DateTime(2026, 7, 14));
  });

  test(
    'rejects reference IDs when selecting an amount from a headerless row',
    () {
      final transactions = parser.parseSpreadsheetRows([
        ['14 Jun 26', 'NETFLIX.COM', '125314083133', '499.00', '84,120.50'],
        ['14 Jul 26', 'NETFLIX.COM', '617380546956', '499.00', '83,621.50'],
      ]);

      expect(transactions, hasLength(2));
      expect(transactions.first.date, DateTime(2026, 6, 14));
      expect(transactions.first.amount, 499.00);
      expect(transactions.last.amount, 499.00);
    },
  );

  test(
    'selects the debit without concatenating a merged debit/balance cell',
    () {
      final transactions = parser.parseSpreadsheetRows([
        ['Date', 'Description', 'Debit', 'Balance'],
        ['14/06/26', 'NETFLIX.COM', '499.00 84,120.50', '84,120.50'],
      ]);

      expect(transactions, hasLength(1));
      expect(transactions.single.amount, 499.00);
    },
  );

  test('preserves legitimate identical bank transactions on the same day', () {
    final transactions = parser.parseText('''
14/06/26 APP STORE 99.00
14/06/26 APP STORE 99.00
''');

    expect(transactions, hasLength(2));
  });

  test(
    'parses CSV or Google Sheets rows with Date, Description, Amount order',
    () {
      final transactions = parser.parseSpreadsheetRows([
        ['Date', 'Description', 'Amount'],
        ['2026-01-10', 'Netflix', '15.99'],
        ['2026-02-10', 'Netflix', '15.99'],
        ['2026-03-10', 'Netflix', '15.99'],
      ]);

      expect(transactions, hasLength(3));
      expect(transactions.first.description, 'Netflix');
      expect(parser.analyzeRecurrence(transactions), hasLength(1));
    },
  );

  test('parses native Excel workbooks', () {
    final workbook = Excel.createExcel();
    final sheet = workbook['Transactions'];
    sheet.appendRow([
      TextCellValue('Date'),
      TextCellValue('Description'),
      TextCellValue('Amount'),
    ]);
    sheet.appendRow([
      DateCellValue(year: 2026, month: 1, day: 10),
      TextCellValue('Spotify'),
      DoubleCellValue(9.99),
    ]);
    sheet.appendRow([
      DateCellValue(year: 2026, month: 2, day: 10),
      TextCellValue('Spotify'),
      DoubleCellValue(9.99),
    ]);
    final bytes = Uint8List.fromList(workbook.encode()!);

    final transactions = parser.parseXlsxBytes(bytes);

    expect(transactions, hasLength(2));
    expect(transactions.first.date, DateTime(2026, 1, 10));
    expect(transactions.first.description, 'Spotify');
    expect(transactions.first.amount, 9.99);
  });

  test('detects a monthly recurring charge and estimates its next date', () {
    final candidates = parser.analyzeRecurrence([
      Transaction(
        date: DateTime(2025, 1, 10),
        description: 'Netflix',
        amount: 15.99,
      ),
      Transaction(
        date: DateTime(2025, 2, 10),
        description: 'Netflix',
        amount: 15.99,
      ),
      Transaction(
        date: DateTime(2025, 3, 10),
        description: 'Netflix',
        amount: 15.99,
      ),
    ]);

    expect(candidates, hasLength(1));
    expect(candidates.single.billingCycle, BillingCycle.monthly);
    expect(candidates.single.nextDate, DateTime(2025, 4, 10));
    expect(candidates.single.frequencyCount, 3);
  });

  test('reads a bank export with debit and credit columns', () {
    final transactions = parser.parseSpreadsheetRows([
      ['Transaction Date', 'Narration', 'Debit', 'Credit', 'Balance'],
      ['10/01/2026', 'NETFLIX.COM*1234', '15.99', '', '1000.00'],
      ['10/02/2026', 'NETFLIX INTL*5521', '15.99', '', '984.01'],
      ['10/03/2026', 'NETFLIX.COM*9832', '15.99', '', '968.02'],
    ]);
    expect(transactions, hasLength(3));
    expect(parser.analyzeRecurrence(transactions), hasLength(1));
  });

  test('accepts negative debit signs used by some bank exports', () {
    final transactions = parser.parseSpreadsheetRows([
      ['Date', 'Merchant', 'Amount'],
      ['2026-01-10', 'Spotify AB', '-9.99'],
      ['2026-02-10', 'Spotify AB', '-9.99'],
    ]);

    expect(transactions, hasLength(2));
    expect(transactions.first.amount, 9.99);
    expect(parser.analyzeRecurrence(transactions), hasLength(1));
  });

  test('imports a direct subscription list without payment history', () {
    final subscriptions = parser.parseSubscriptionListRows([
      ['Service Name', 'Amount', 'Billing Cycle', 'Next Renewal Date'],
      ['Netflix', '15.99', 'Monthly', '2026-11-10'],
      ['Adobe Creative Cloud', '59.99', 'Yearly', '2027-03-01'],
    ]);

    expect(subscriptions, hasLength(2));
    expect(subscriptions.first.name, 'Netflix');
    expect(subscriptions.first.billingCycle, BillingCycle.monthly);
    expect(subscriptions.first.frequencyCount, 1);
    expect(subscriptions.first.confidence, 0.98);
  });

  test('parses positioned transaction columns across every PDF page', () async {
    final document = PdfDocument();
    final font = PdfStandardFont(PdfFontFamily.helvetica, 11);
    final rows = [
      ['10/01/2026', 'Netflix.com*1234', '15.99'],
      ['10/02/2026', 'Netflix International', '15.99'],
      ['10/03/2026', 'Spotify AB', '9.99'],
      ['10/04/2026', 'Spotify Online', '9.99'],
    ];
    for (var pageIndex = 0; pageIndex < 2; pageIndex++) {
      final page = document.pages.add();
      for (var rowIndex = 0; rowIndex < 2; rowIndex++) {
        final row = rows[(pageIndex * 2) + rowIndex];
        final top = 40.0 + (rowIndex * 28);
        page.graphics.drawString(
          row[0],
          font,
          bounds: Rect.fromLTWH(20, top, 90, 18),
        );
        page.graphics.drawString(
          row[1],
          font,
          bounds: Rect.fromLTWH(140, top, 190, 18),
        );
        page.graphics.drawString(
          row[2],
          font,
          bounds: Rect.fromLTWH(390, top, 70, 18),
        );
      }
    }
    final pdf = File('${tempDirectory.path}/positioned_statement.pdf');
    await pdf.writeAsBytes(document.saveSync());
    document.dispose();

    final transactions = await parser.parsePdfFile(pdf);

    expect(transactions, hasLength(4));
    expect(
      transactions.map((transaction) => transaction.description),
      contains('Netflix.com*1234'),
    );
    expect(transactions.last.date, DateTime(2026, 4, 10));
  });
}
