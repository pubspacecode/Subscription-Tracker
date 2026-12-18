import 'package:flutter_test/flutter_test.dart';
import 'package:subscription_tracker/core/notifications/notification_service.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';

void main() {
  Subscription subscription(String currency, double amount) =>
      Subscription.create(
        name: 'Netflix',
        amount: amount,
        currency: currency,
        billingCycle: BillingCycle.monthly,
        nextRenewalDate: DateTime(2027, 1, 1),
        category: 'Entertainment',
      );

  test('renewal reminders show amounts in the currency\'s own format', () {
    expect(
      NotificationService.renewalMessage(subscription('USD', 15.49)),
      'Your Netflix subscription renews soon for \$15.49.',
    );
    expect(
      NotificationService.renewalMessage(subscription('JPY', 1490)),
      contains('¥1,490'),
    );
    expect(
      NotificationService.renewalMessage(subscription('JPY', 1490)),
      isNot(contains('.00')),
    );
    expect(
      NotificationService.renewalMessage(subscription('INR', 649)),
      contains('649.00'),
    );
  });

  test('an unknown currency code still produces a readable reminder', () {
    expect(
      NotificationService.renewalMessage(subscription('XYZ', 3)),
      contains('3'),
    );
  });
}
