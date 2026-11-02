import 'package:flutter_test/flutter_test.dart';
import 'package:subscription_tracker/features/subscriptions/data/price_record.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';

void main() {
  group('Subscription JSON serialization', () {
    test('preserves every persisted field through a JSON round trip', () {
      final subscription = Subscription(
        id: 'netflix',
        name: 'Netflix',
        amount: 15.49,
        currency: 'USD',
        billingCycle: BillingCycle.monthly,
        nextRenewalDate: DateTime.utc(2026, 2, 28),
        category: 'Streaming',
        isActive: false,
        notes: '4K plan',
        reminderEnabled: false,
        createdAt: DateTime.utc(2025, 1, 1),
        url: 'https://netflix.com',
        paymentMethod: 'Visa',
        isFreeTrial: true,
        listName: 'Personal',
        iconCodePoint: 123,
        colorValue: 456,
        imagePath: '/tmp/netflix.png',
        logoAssetPath: 'assets/catalog/brand-logos/orbit_netflix.png',
        isCustom: true,
        isDeleted: true,
        recurrenceFrequency: 2,
        recurrencePeriod: 'Month',
        startDate: DateTime.utc(2024, 1, 1),
        usageNotificationFrequency: 'Every 1 week',
        renewalReminderDays: 7,
        priceHistory: [
          PriceRecord(amount: 12.99, effectiveFrom: DateTime.utc(2024, 1, 1)),
        ],
      );

      final restored = Subscription.fromJson(subscription.toJson());

      expect(restored.toJson(), subscription.toJson());
    });

    test('uses safe defaults when loading older backup data', () {
      final restored = Subscription.fromJson({
        'id': 'legacy',
        'name': 'Legacy plan',
        'amount': 10,
        'currency': 'USD',
        'billingCycle': BillingCycle.yearly.index,
        'nextRenewalDate': '2026-01-01T00:00:00.000Z',
        'category': 'Other',
        'createdAt': '2025-01-01T00:00:00.000Z',
      });

      expect(restored.isActive, isTrue);
      expect(restored.reminderEnabled, isTrue);
      expect(restored.recurrenceFrequency, 1);
      expect(restored.recurrencePeriod, 'Year');
      expect(restored.renewalReminderDays, 1);
      expect(restored.priceHistory, isNull);
      expect(restored.isCustom, isFalse);
    });
  });

  group('Subscription recurrence', () {
    Subscription subscription({
      required DateTime nextRenewal,
      String period = 'Month',
      int frequency = 1,
    }) => Subscription.create(
      name: 'Test service',
      amount: 10,
      currency: 'USD',
      billingCycle: BillingCycle.monthly,
      nextRenewalDate: nextRenewal,
      category: 'Other',
      recurrencePeriod: period,
      recurrenceFrequency: frequency,
    );

    test('matches recurring daily and weekly renewal dates', () {
      final daily = subscription(
        nextRenewal: DateTime(2026, 1, 1),
        period: 'Day',
        frequency: 3,
      );
      final weekly = subscription(
        nextRenewal: DateTime(2026, 1, 5),
        period: 'Week',
        frequency: 2,
      );

      expect(daily.renewsOn(DateTime(2026, 1, 4)), isTrue);
      expect(daily.renewsOn(DateTime(2026, 1, 3)), isFalse);
      expect(weekly.renewsOn(DateTime(2026, 1, 19)), isTrue);
      expect(weekly.renewsOn(DateTime(2026, 1, 12)), isFalse);
    });

    test('clamps monthly and yearly renewals to shorter months', () {
      final monthly = subscription(nextRenewal: DateTime(2026, 1, 31));
      final yearly = subscription(
        nextRenewal: DateTime(2024, 2, 29),
        period: 'Year',
      );

      expect(monthly.renewsOn(DateTime(2026, 2, 28)), isTrue);
      expect(monthly.renewsOn(DateTime(2026, 3, 31)), isTrue);
      expect(yearly.renewsOn(DateTime(2025, 2, 28)), isTrue);
      expect(yearly.renewsOn(DateTime(2028, 2, 29)), isTrue);
    });

    test('finds the next future occurrence from an expired stored date', () {
      final monthly = subscription(nextRenewal: DateTime(2026, 1, 31));
      final weekly = subscription(
        nextRenewal: DateTime(2026, 1, 5),
        period: 'Week',
        frequency: 2,
      );

      expect(
        monthly.nextRenewalOnOrAfter(DateTime(2026, 2, 10)),
        DateTime(2026, 2, 28),
      );
      expect(
        weekly.nextRenewalOnOrAfter(DateTime(2026, 1, 20)),
        DateTime(2026, 2, 2),
      );
    });
  });
}
