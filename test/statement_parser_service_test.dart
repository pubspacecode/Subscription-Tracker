import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:subscription_tracker/features/subscriptions/application/statement_parser_service.dart';
import 'package:subscription_tracker/features/subscriptions/data/service_model.dart';
import 'package:subscription_tracker/features/subscriptions/data/service_repository.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';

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
}
