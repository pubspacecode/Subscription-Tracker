import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:subscription_tracker/core/database/hive_service.dart';
import 'package:subscription_tracker/core/presentation/currency_guard.dart';
import 'package:subscription_tracker/features/settings/data/exchange_rate_provider.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';

void main() {
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('currency_guard_');
    Hive.init(dir.path);
    Hive.registerAdapter(SubscriptionAdapter());
    Hive.registerAdapter(BillingCycleAdapter());
    await Hive.openBox<Subscription>(HiveService.subscriptionBoxName);
    await Hive.openBox(HiveService.settingsBoxName);
    await HiveService.subscriptionBox.put(
      'eur',
      Subscription.create(
        name: 'EUR plan',
        amount: 10,
        currency: 'EUR',
        billingCycle: BillingCycle.monthly,
        nextRenewalDate: DateTime(2026, 12, 31),
        category: 'Other',
      ),
    );
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  for (final rates in [
    <String, double>{},
    {'EUR': 0.0},
    {'EUR': double.nan},
  ]) {
    testWidgets(
      'unavailable rates block totals but keep settings reachable: $rates',
      (tester) async {
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const Scaffold(body: Text('Unsafe total')),
            ),
            GoRoute(
              path: '/settings',
              builder: (_, _) => const Scaffold(body: Text('Preferences')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              exchangeRateProvider.overrideWith((ref) async => rates),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              builder: (_, child) =>
                  CurrencyGuard(router: router, child: child!),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Unsafe total'), findsNothing);
        expect(find.text('Open settings'), findsOneWidget);
        await tester.tap(find.text('Open settings'));
        await tester.pumpAndSettle();
        expect(find.text('Preferences'), findsOneWidget);
        expect(tester.takeException(), null);
      },
    );
  }
  testWidgets('valid rates allow totals without adding a bottom attribution', (
    tester,
  ) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Verified total')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          exchangeRateProvider.overrideWith((ref) async => {'EUR': 0.8}),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          builder: (_, child) => CurrencyGuard(router: router, child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Verified total'), findsOneWidget);
    expect(find.text('Estimated rates by ExchangeRate-API'), findsNothing);
    expect(tester.takeException(), null);
  });
}
