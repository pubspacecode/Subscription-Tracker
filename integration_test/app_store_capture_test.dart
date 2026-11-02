import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:subscription_tracker/core/database/hive_service.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';
import 'package:subscription_tracker/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('capture authentic Renewlia App Store screens', (tester) async {
    const landscape = bool.fromEnvironment('CAPTURE_LANDSCAPE');
    await SystemChrome.setPreferredOrientations(
      landscape
          ? const [DeviceOrientation.landscapeLeft]
          : const [DeviceOrientation.portraitUp],
    );
    await HiveService.init();
    await HiveService.settingsBox.put('onboarding_completed_v1', true);
    await HiveService.settingsBox.put('selected_market_code_v1', 'US');
    await app.main();
    await tester.pump();
    await tester.pumpAndSettle(const Duration(seconds: 2));

    final now = DateTime.now();
    await HiveService.subscriptionBox.clear();
    final samples = <Subscription>[
      Subscription.create(name: 'StreamFlix', amount: 15.99, currency: 'USD', billingCycle: BillingCycle.monthly, nextRenewalDate: DateTime(now.year, now.month, now.day + 2), category: 'Streaming', renewalReminderDays: 3, usageNotificationFrequency: 'Weekly'),
      Subscription.create(name: 'CloudBox', amount: 9.99, currency: 'USD', billingCycle: BillingCycle.monthly, nextRenewalDate: DateTime(now.year, now.month, now.day + 5), category: 'Storage', renewalReminderDays: 2),
      Subscription.create(name: 'TuneWave', amount: 10.99, currency: 'USD', billingCycle: BillingCycle.monthly, nextRenewalDate: DateTime(now.year, now.month, now.day + 9), category: 'Music', renewalReminderDays: 1),
      Subscription.create(name: 'FitTrack', amount: 59.99, currency: 'USD', billingCycle: BillingCycle.yearly, nextRenewalDate: DateTime(now.year, now.month, now.day + 12), category: 'Health & Fitness'),
      Subscription.create(name: 'DesignDesk', amount: 12.00, currency: 'USD', billingCycle: BillingCycle.monthly, nextRenewalDate: DateTime(now.year, now.month, now.day + 16), category: 'Productivity'),
      Subscription.create(name: 'ReadMore', amount: 7.99, currency: 'USD', billingCycle: BillingCycle.monthly, nextRenewalDate: DateTime(now.year, now.month, now.day + 22), category: 'Books'),
    ];
    await HiveService.subscriptionBox.addAll(samples);
    await HiveService.settingsBox.put('selected_currency', 'USD');
    await tester.pumpAndSettle(const Duration(seconds: 2));

    if (find.text('Skip').evaluate().isNotEmpty) {
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle(const Duration(seconds: 2));
    }
    Future<void> capture(String name) async {
      await tester.pumpAndSettle(const Duration(seconds: 2));
      await binding.takeScreenshot(name);
    }

    await capture('home');
    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2').first);
    await tester.pumpAndSettle();
    await capture('calendar');
    await tester.tap(find.text('Analytics'));
    await tester.pumpAndSettle();
    await capture('analytics');
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    if (!landscape) {
      await SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    }
    await tester.pumpAndSettle(const Duration(seconds: 2));
    if (find.text('Notifications').evaluate().isEmpty) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -900));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Notifications').first);
    await tester.pumpAndSettle();
    await capture('notifications');
    await tester.tap(find.text('Subs'));
    await tester.pumpAndSettle();
    if (find.text('StreamFlix').evaluate().isNotEmpty) {
      await tester.tap(find.text('StreamFlix').first);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -280));
      await tester.pumpAndSettle();
      await capture('subscription-detail');
      if (find.text('Edit').evaluate().isNotEmpty) {
        await tester.tap(find.text('Edit').first);
        await tester.pumpAndSettle();
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -1400));
        await tester.pumpAndSettle();
        await capture('usage-reminders');
      }
    } else {
      await capture('subscription-detail');
      await capture('usage-reminders');
    }
    expect(tester.takeException(), isNull);
  });
}
