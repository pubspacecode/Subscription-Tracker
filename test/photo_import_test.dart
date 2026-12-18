import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:subscription_tracker/core/database/hive_service.dart';
import 'package:subscription_tracker/features/settings/data/currency_provider.dart';
import 'package:subscription_tracker/features/subscriptions/application/photo_import_analyzer.dart';
import 'package:subscription_tracker/features/subscriptions/application/photo_text.dart';
import 'package:subscription_tracker/features/subscriptions/application/statement_parser_service.dart';
import 'package:subscription_tracker/features/subscriptions/data/service_model.dart';
import 'package:subscription_tracker/features/subscriptions/data/service_repository.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';

/// Builds recognised lines the way an OCR engine returns them: one block per
/// column cell, in arbitrary order, optionally on a tilted page.
OcrPage page(List<List<String>> rows, {double tilt = 0, bool shuffle = true}) {
  final lines = <OcrLine>[];
  for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
    var x = 40.0;
    for (final cell in rows[rowIndex]) {
      final width = cell.length * 11.0;
      final y = 60.0 + rowIndex * 36 + x * math.tan(tilt);
      lines.add(
        OcrLine(
          text: cell,
          left: x,
          top: y,
          width: width,
          height: 22,
          angle: tilt,
        ),
      );
      x += width + 40;
    }
  }
  if (shuffle) lines.sort((a, b) => a.left.compareTo(b.left));
  return OcrPage(lines: lines);
}

void main() {
  late Directory tempDirectory;
  late StatementParserService statements;
  late ServiceRepository services;
  final codes = {for (final currency in supportedCurrencies) currency.code};

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp('photo_');
    Hive.init(tempDirectory.path);
    Hive.registerAdapter(ServiceModelAdapter());
    final box = await Hive.openBox<ServiceModel>('services');
    await Hive.openBox(HiveService.settingsBoxName);
    services = ServiceRepository(box);
    statements = StatementParserService(services);
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  PhotoImportAnalyzer analyzer({String currency = 'USD'}) =>
      PhotoImportAnalyzer(
        statementParser: statements,
        services: services.getAllServices(),
        preferredCurrency: currency,
        supportedCurrencies: codes,
        today: DateTime(2026, 12, 17),
      );

  test('rows are rebuilt from column blocks on a tilted photo', () {
    final rows = PhotoRows.build(
      page([
        ['02/01/2026', 'NETFLIX.COM', '15.49'],
        ['02/02/2026', 'NETFLIX.COM', '15.49'],
      ], tilt: 0.04).lines,
    );
    expect(rows.map((row) => row.text), [
      '02/01/2026  NETFLIX.COM  15.49',
      '02/02/2026  NETFLIX.COM  15.49',
    ]);
  });

  test('a photographed statement page finds repeating payments', () {
    final result = analyzer().analyze([
      page([
        ['Date', 'Description', 'Amount'],
        ['10/01/2026', 'SPOTIFY P1A2B3', '11.99'],
        ['14/01/2026', 'TESCO STORES 3120', '41.20'],
        ['10/02/2026', 'SPOTIFY P4C5D6', '11.99'],
        ['10/03/2026', 'SPOTIFY P7E8F9', '11.99'],
      ], tilt: -0.03),
    ]);
    expect(result.kind, PhotoImportKind.statement);
    expect(result.subscriptions.single.name, 'Spotify');
    expect(result.subscriptions.single.frequencyCount, 3);
  });

  test('a receipt picks the total, not tax or subtotal', () {
    final details = analyzer(currency: 'INR').analyze([
      page([
        ['Apple'],
        ['Receipt'],
        ['Netflix'],
        ['Premium (Monthly)'],
        ['Renews 14 Jan 2027'],
        ['Subtotal', '₹550.00'],
        ['GST', '₹99.00'],
        ['Total', '₹649.00'],
      ]),
    ]);
    expect(details.kind, PhotoImportKind.single);
    expect(details.details.name, 'Netflix');
    expect(details.details.amount, 649);
    expect(details.details.currencyCode, 'INR');
    expect(details.details.cycle?.cycle, BillingCycle.monthly);
    expect(details.details.nextRenewal, DateTime(2027, 1, 14));
  });

  test('a plan screen in German with comma decimals', () {
    final details = analyzer(currency: 'EUR').analyze([
      page([
        ['Disney+'],
        ['Premium-Abo'],
        ['10,99 € / Monat'],
        ['Nächste Zahlung am 03.01.2027'],
      ]),
    ]).details;
    expect(details.name, 'Disney+');
    expect(details.amount, 10.99);
    expect(details.currencyCode, 'EUR');
    expect(details.cycle?.cycle, BillingCycle.monthly);
    expect(details.nextRenewal, DateTime(2027, 1, 3));
  });

  test('a Japanese yearly plan in yen', () {
    final details = analyzer(currency: 'JPY').analyze([
      page([
        ['Amazonプライム'],
        ['年額プラン'],
        ['¥5,900'],
        ['次回更新日 2027年3月14日'],
      ]),
    ]).details;
    expect(details.amount, 5900);
    expect(details.currencyCode, 'JPY');
    expect(details.cycle?.cycle, BillingCycle.yearly);
    expect(details.nextRenewal, DateTime(2027, 3, 14));
  });

  test('a past payment date becomes the next renewal', () {
    final details = analyzer().analyze([
      page([
        ['Your receipt from Spotify'],
        ['Date paid', 'Nov 3, 2026'],
        ['Spotify Premium Individual', '\$11.99/month'],
        ['Total', '\$11.99'],
      ]),
    ]).details;
    expect(details.name, 'Spotify');
    expect(details.amount, 11.99);
    expect(details.nextRenewal, DateTime(2027, 1, 3));
  });

  test('a quarterly plan and a free trial', () {
    final details = analyzer().analyze([
      page([
        ['Headspace'],
        ['Free trial ends Jan 20, 2027'],
        ['Then \$29.99 every 3 months'],
      ]),
    ]).details;
    expect(details.amount, 29.99);
    expect(details.cycle, (cycle: BillingCycle.monthly, multiplier: 3));
    expect(details.isFreeTrial, isTrue);
    expect(details.nextRenewal, DateTime(2027, 1, 20));
  });

  test('a store subscriptions page with several entries', () {
    final result = analyzer().analyze([
      page([
        ['9:41'],
        ['Subscriptions'],
        ['Active'],
        ['Netflix'],
        ['Standard'],
        ['Renews 14 March'],
        ['Spotify'],
        ['Premium Individual'],
        ['Renews 2 January'],
        ['YouTube Premium'],
        ['\$13.99/month'],
        ['Renews 28 December'],
      ]),
    ]);
    expect(result.kind, PhotoImportKind.subscriptionList);
    expect(
      result.subscriptions.map((s) => s.name),
      ['Netflix', 'Spotify', 'YouTube Premium'],
    );
    expect(result.subscriptions[0].nextDate, DateTime(2027, 3, 14));
    expect(result.subscriptions[1].nextDate, DateTime(2027, 1, 2));
    expect(result.subscriptions[2].amount, 13.99);
    expect(result.subscriptions[2].nextDate, DateTime(2026, 12, 28));
  });

  test('an unknown service uses a label or the most prominent text', () {
    final labelled = analyzer().analyze([
      page([
        ['Invoice #2231'],
        ['Plan: Acme Cloud Backup'],
        ['Amount due', '\$4.00'],
      ]),
    ]).details;
    expect(labelled.name, 'Acme Cloud Backup');
    expect(labelled.amount, 4);
  });

  test('a photo with no subscription details reports nothing', () {
    final result = analyzer().analyze([
      page([
        ['Hello world'],
      ]),
    ]);
    expect(result.details.amount, isNull);
  });

  group('edge cases', () {
    test('the status-bar clock, order and phone numbers are not prices', () {
      final details = analyzer().analyze([
        page([
          ['9:41', '87%'],
          ['Order #4417820931'],
          ['Call 1-800-275-2273'],
          ['Paramount+'],
          ['Essential plan'],
          ['\$7.99/month'],
        ]),
      ]).details;
      expect(details.amount, 7.99);
      expect(details.name, 'Paramount+');
    });

    test('a discount percentage and the was-price are skipped', () {
      final details = analyzer().analyze([
        page([
          ['Duolingo Super'],
          ['Save 40%'],
          ['Was \$119.99'],
          ['\$71.99/year'],
        ]),
      ]).details;
      expect(details.amount, 71.99);
      expect(details.cycle?.cycle, BillingCycle.yearly);
    });

    test('ambiguous numeric dates follow the user\'s currency region', () {
      final us = analyzer().analyze([
        page([
          ['Spotify'],
          ['Next payment 02/03/2027'],
          ['\$11.99/month'],
        ]),
      ]).details;
      expect(us.nextRenewal, DateTime(2027, 2, 3));

      final uk = analyzer(currency: 'GBP').analyze([
        page([
          ['Spotify'],
          ['Next payment 02/03/2027'],
          ['£11.99/month'],
        ]),
      ]).details;
      expect(uk.nextRenewal, DateTime(2027, 3, 2));
    });

    test('a price without a name still fills the amount', () {
      final details = analyzer().analyze([
        page([
          ['\$4.99'],
        ]),
      ]).details;
      expect(details.amount, 4.99);
      expect(details.name, isNull);
    });

    test('an empty photo is reported as nothing', () {
      final result = analyzer().analyze([const OcrPage(lines: [])]);
      expect(result.kind, PhotoImportKind.nothing);
    });

    test('a renewal far in the past is moved to the next future date', () {
      final details = analyzer().analyze([
        page([
          ['iCloud+'],
          ['Paid on 15 Mar 2024'],
          ['Total', '\$2.99/month'],
        ]),
      ]).details;
      expect(details.nextRenewal, DateTime(2027, 1, 15));
    });

    test('several pages are read together as one statement', () {
      final result = analyzer().analyze([
        page([
          ['05/01/2026', 'NETFLIX.COM', '15.49'],
          ['09/01/2026', 'COFFEE HOUSE', '4.20'],
        ]),
        page([
          ['05/02/2026', 'NETFLIX.COM', '15.49'],
          ['05/03/2026', 'NETFLIX.COM', '15.49'],
        ]),
      ]);
      expect(result.kind, PhotoImportKind.statement);
      expect(result.subscriptions.single.name, 'Netflix');
    });

    test('an upside-down-ordered OCR result still rebuilds rows', () {
      final shuffled = page([
        ['Netflix'],
        ['\$15.49/month'],
      ]).lines.reversed.toList();
      final details = analyzer().analyze([OcrPage(lines: shuffled)]).details;
      expect(details.amount, 15.49);
      expect(details.name, 'Netflix');
    });
  });
}
