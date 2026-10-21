import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:subscription_tracker/core/database/hive_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:subscription_tracker/main.dart' as app;
import 'package:subscription_tracker/core/notifications/notification_service.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'cold launch, navigation, and real native pending reminder lifecycle',
    (tester) async {
      await app.main();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      if (find.text('Skip').evaluate().isNotEmpty) {
        if (const bool.fromEnvironment('QA_ONBOARDING_CAPTURE')) {
          print('QA_ONBOARDING_READY');
          await Future<void>.delayed(const Duration(seconds: 20));
        }
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
      }
      final service = NotificationService();
      await service.init();
      await service.refreshFromStore();
      expect(find.text('Subs'), findsOneWidget);
      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), null);
      await tester.tap(find.text('Analytics'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), null);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Preferred currency'), findsOneWidget);
      if (const bool.fromEnvironment('QA_SCREENSHOT_HOLD')) {
        // Optional host capture window; normal test runs do not wait.
        print('QA_CAPTURE_READY');
        await Future<void>.delayed(const Duration(seconds: 20));
      }
      final a = Subscription(
        id: 'native-a',
        name: 'Native A',
        amount: 10,
        currency: 'USD',
        billingCycle: BillingCycle.monthly,
        nextRenewalDate: DateTime(2027, 1, 31),
        category: 'Other',
        createdAt: DateTime.now(),
        renewalReminderDays: 3,
      );
      final b = Subscription(
        id: 'native-b',
        name: 'Native B',
        amount: 20,
        currency: 'USD',
        billingCycle: BillingCycle.yearly,
        nextRenewalDate: DateTime(2027, 2, 28),
        category: 'Other',
        createdAt: DateTime.now(),
        recurrencePeriod: 'Year',
      );
      // Provisional authorization is silent and limited to this isolated QA simulator.
      // Actual alert authorization/delivery remains a physical-device acceptance check.
      await service.flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, provisional: true);
      await HiveService.settingsBox.put('notifications_enabled', true);
      await service.rescheduleAll([a, b]);
      expect(
        HiveService.settingsBox.get('reminder_schedule_count'),
        greaterThan(0),
      );
      var pending = await service.flutterLocalNotificationsPlugin
          .pendingNotificationRequests();
      expect(pending, isNotEmpty);
      expect(pending.length, lessThanOrEqualTo(60));
      expect(pending.map((p) => p.id).toSet().length, pending.length);
      expect(pending.map((p) => p.payload).toSet(), {'native-a', 'native-b'});
      b.isActive = false;
      await service.rescheduleAll([a, b]);
      pending = await service.flutterLocalNotificationsPlugin
          .pendingNotificationRequests();
      expect(pending.every((p) => p.payload == 'native-a'), true);
      await service.rescheduleAll([]);
      expect(
        await service.flutterLocalNotificationsPlugin
            .pendingNotificationRequests(),
        isEmpty,
      );
      expect(tester.takeException(), null);
    },
  );
}
