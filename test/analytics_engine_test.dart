import 'package:subscription_tracker/features/subscriptions/data/price_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subscription_tracker/features/analytics/analytics_engine.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';

Subscription sub({
  required String id,
  required double amount,
  required String period,
  String category = 'Streaming',
  DateTime? renewal,
}) => Subscription(
  id: id,
  name: id,
  amount: amount,
  currency: 'USD',
  billingCycle: BillingCycle.monthly,
  nextRenewalDate: renewal ?? DateTime.now().add(const Duration(days: 1)),
  category: category,
  createdAt: DateTime(2020),
  recurrencePeriod: period,
);

void main() {
  group('AnalyticsEngine', () {
    test(
      'price-history lifetime estimate never double-counts the current period',
      () {
        final s = sub(id: 'a', amount: 20, period: 'Month')
          ..priceEffectiveFrom = DateTime(2026, 4, 1)
          ..priceHistory = [
            PriceRecord(amount: 10, effectiveFrom: DateTime(2026, 1, 1)),
          ];
        expect(
          AnalyticsEngine.estimatedLifetimeSpend(s, DateTime(2026, 7, 1)),
          90,
        );
      },
    );

    test(
      'forecast includes month-end boundary and retains original billing day',
      () {
        final monthly = sub(
          id: 'a',
          amount: 10,
          period: 'Month',
          renewal: DateTime(2026, 1, 31),
        );
        expect(
          AnalyticsEngine.projectedMonths([monthly], DateTime(2026, 1, 1), 3),
          {0: 10.0, 1: 10.0, 2: 10.0},
        );
      },
    );
    test(
      'daily forecast fast-forwards decades-old anchors without truncating',
      () {
        final daily = sub(
          id: 'a',
          amount: 1,
          period: 'Day',
          renewal: DateTime(1990, 1, 1),
        );
        expect(
          AnalyticsEngine.projectedMonths([daily], DateTime(2026, 1, 1), 2),
          {0: 31.0, 1: 28.0},
        );
      },
    );

    test('normalizes each recurrence period to a monthly amount', () {
      expect(
        AnalyticsEngine.monthlyOf(sub(id: 'day', amount: 1, period: 'Day')),
        closeTo(365 / 12, 0.0001),
      );
      expect(
        AnalyticsEngine.monthlyOf(sub(id: 'week', amount: 7, period: 'Week')),
        closeTo(7 * 52 / 12, 0.0001),
      );
      expect(
        AnalyticsEngine.monthlyOf(
          sub(id: 'month', amount: 20, period: 'Month'),
        ),
        20,
      );
      expect(
        AnalyticsEngine.monthlyOf(sub(id: 'year', amount: 120, period: 'Year')),
        10,
      );
    });

    test('calculates totals, categories, and what-if exclusions', () {
      final engine = AnalyticsEngine([
        sub(id: 'netflix', amount: 15, period: 'Month', category: 'Streaming'),
        sub(id: 'spotify', amount: 60, period: 'Year', category: 'Music'),
      ]);

      expect(engine.monthlyTotal, 20);
      expect(engine.annualTotal, 240);
      expect(engine.categoryMonthlyTotals, {'Streaming': 15.0, 'Music': 5.0});
      expect(engine.dominantCategory, 'Streaming');
      expect(engine.dominantCategoryPercent(), 75);
      expect(engine.simulateMonthlyWithout({'netflix'}), 5);
    });

    test('sorts upcoming renewals and creates seven-day clusters', () {
      final now = DateTime.now();
      final engine = AnalyticsEngine([
        sub(
          id: 'later',
          amount: 10,
          period: 'Month',
          renewal: now.add(const Duration(days: 8)),
        ),
        sub(
          id: 'first',
          amount: 10,
          period: 'Month',
          renewal: now.add(const Duration(days: 2)),
        ),
        sub(
          id: 'second',
          amount: 20,
          period: 'Month',
          renewal: now.add(const Duration(days: 5)),
        ),
      ]);

      expect(engine.renewalsInNextDays(7).map((s) => s.id), [
        'first',
        'second',
      ]);
      expect(engine.renewalClusters, hasLength(1));
      expect(engine.renewalClusters.single.totalCost, 40);
    });
  });
}
