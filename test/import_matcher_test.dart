import 'package:flutter_test/flutter_test.dart';
import 'package:subscription_tracker/features/subscriptions/application/import_matcher.dart';
import 'package:subscription_tracker/features/subscriptions/application/statement_models.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';

void main() {
  Subscription saved(
    String name,
    double amount, {
    String currency = 'USD',
    bool deleted = false,
  }) {
    final subscription = Subscription.create(
      name: name,
      amount: amount,
      currency: currency,
      billingCycle: BillingCycle.monthly,
      nextRenewalDate: DateTime(2026, 4, 2),
      category: 'Other',
    );
    subscription.isDeleted = deleted;
    return subscription;
  }

  DetectedSubscription found(String name, double amount) =>
      DetectedSubscription(
        name: name,
        amount: amount,
        billingCycle: BillingCycle.monthly,
        nextDate: DateTime(2026, 4, 2),
        lastPaymentDate: DateTime(2026, 3, 2),
        frequencyCount: 3,
        confidence: 0.9,
      );

  Subscription? match(DetectedSubscription detected, List<Subscription> list) =>
      ImportMatcher.existingMatch(detected, list, statementCurrency: 'USD');

  test('the same subscription imported again is recognised', () {
    final netflix = saved('Netflix', 15.49);
    expect(match(found('Netflix', 15.49), [netflix]), same(netflix));
  });

  test('renamed entries and price rises still match', () {
    final family = saved('Netflix Family', 15.49);
    expect(match(found('Netflix', 17.99), [family]), same(family));
    final disney = saved('Disney Plus', 8.99);
    expect(match(found('Disney+', 8.99), [disney]), same(disney));
  });

  test('different plans from one company stay separate', () {
    final small = saved('Apple Services', 0.99);
    expect(match(found('Apple Services', 2.99), [small]), isNull);
    final big = saved('Apple Services', 2.99);
    expect(match(found('Apple Services', 2.99), [small, big]), same(big));
  });

  test('other services, deleted entries and short names do not match', () {
    expect(match(found('Netflix', 15.49), [saved('Spotify', 15.49)]), isNull);
    expect(
      match(found('Netflix', 15.49), [saved('Netflix', 15.49, deleted: true)]),
      isNull,
    );
    expect(match(found('Max', 9.99), [saved('Max Fashion', 9.99)]), isNull);
  });

  test('amounts in another currency are matched by name only', () {
    final inr = saved('Spotify', 119, currency: 'INR');
    expect(match(found('Spotify', 9.99), [inr]), same(inr));
  });
}
