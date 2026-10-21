import 'package:flutter_test/flutter_test.dart';
import 'package:subscription_tracker/core/notifications/notification_service.dart';

void main() {
  group('NotificationService usage intervals', () {
    test('parses every supported usage frequency into days', () {
      expect(NotificationService.usageIntervalDays('Every 1 day'), 1);
      expect(NotificationService.usageIntervalDays('Every 3 days'), 3);
      expect(NotificationService.usageIntervalDays('Every 1 week'), 7);
      expect(NotificationService.usageIntervalDays('Every 2 weeks'), 14);
    });

    test('falls back safely for malformed persisted values', () {
      expect(NotificationService.usageIntervalDays(''), 1);
      expect(NotificationService.usageIntervalDays('sometimes'), 1);
      expect(NotificationService.usageIntervalDays('Every zero days'), 1);
      expect(NotificationService.usageIntervalDays('Every 0 days'), 1);
    });
  });

  group('NotificationService renewal scheduling', () {
    test('rolls a past monthly renewal to its next future reminder', () {
      final scheduled = NotificationService.nextFutureRenewalReminder(
        nextRenewalDate: DateTime(2026, 1, 10),
        reminderDaysBefore: 2,
        recurrenceFrequency: 1,
        recurrencePeriod: 'Month',
        alertHour: 9,
        alertMinute: 30,
        now: DateTime(2026, 3, 9, 10),
      );

      expect(scheduled, DateTime(2026, 4, 8, 9, 30));
    });

    test('keeps a future renewal on its configured alert time', () {
      final scheduled = NotificationService.nextFutureRenewalReminder(
        nextRenewalDate: DateTime(2026, 12, 20),
        reminderDaysBefore: 7,
        recurrenceFrequency: 1,
        recurrencePeriod: 'Year',
        alertHour: 8,
        alertMinute: 0,
        now: DateTime(2026, 9, 25),
      );

      expect(scheduled, DateTime(2026, 12, 13, 8));
    });
  });
}
