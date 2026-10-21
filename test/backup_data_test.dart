import 'package:flutter_test/flutter_test.dart';
import 'package:subscription_tracker/core/icloud/backup_data.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';

Map<String, dynamic> fixture() => {
  'version': 4,
  'subscriptions': [
    Subscription.create(
      name: 'Test',
      amount: 10,
      currency: 'USD',
      billingCycle: BillingCycle.monthly,
      nextRenewalDate: DateTime(2026, 1, 31),
      category: 'Other',
    ).toJson(),
  ],
  'lists': [],
  'categories': [],
  'paymentMethods': [],
};
void main() {
  test(
    'current and older supported formats validate before any data writes',
    () {
      for (final version in [1, 2, 3, 4]) {
        final data = fixture()..['version'] = version;
        expect(BackupData.decode(data).subscriptions.single.name, 'Test');
      }
    },
  );
  test('unknown version and missing subscription records fail', () {
    expect(
      () => BackupData.decode(fixture()..['version'] = 999),
      throwsFormatException,
    );
    expect(() => BackupData.decode({'version': 4}), throwsFormatException);
  });
  test('invalid amount, recurrence, and reminder offset fail', () {
    for (final entry in {
      'amount': double.infinity,
      'recurrenceFrequency': 0,
      'recurrencePeriod': 'random',
      'renewalReminderDays': -1,
    }.entries) {
      final data = fixture();
      (data['subscriptions'] as List).first[entry.key] = entry.value;
      expect(() => BackupData.decode(data), throwsFormatException);
    }
  });
  test('duplicate IDs are rejected without silently dropping records', () {
    final data = fixture();
    (data['subscriptions'] as List).add((data['subscriptions'] as List).first);
    expect(() => BackupData.decode(data), throwsFormatException);
  });
  test('backup cannot import billing evidence or unsafe settings', () {
    final data = fixture()
      ..['preferences'] = {'premium_purchase_evidence': 'tampered'};
    expect(() => BackupData.decode(data), throwsFormatException);
  });
  test('invalid hours and types cannot poison reminder scheduling', () {
    for (final value in [-1, 24, 'nine']) {
      expect(
        () => BackupData.decode(
          fixture()..['preferences'] = {'notification_time_hour': value},
        ),
        throwsFormatException,
      );
    }
  });
  test('bad image encoding fails before existing data can be cleared', () {
    final data = fixture();
    final id = data['subscriptions'][0]['id'];
    data['images'] = {id: '***not base64***'};
    expect(() => BackupData.decode(data), throwsFormatException);
  });
  test('invalid history cannot cause a partial restore', () {
    expect(
      () => BackupData.decode(
        fixture()
          ..['spendHistory'] = [
            {'monthKey': 'bad'},
          ],
      ),
      throwsFormatException,
    );
  });
}
