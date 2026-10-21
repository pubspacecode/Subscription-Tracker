import 'package:timezone/timezone.dart' as tz;
import '../scheduling/recurrence.dart';
import '../../features/subscriptions/data/subscription_model.dart';

enum ReminderKind { renewal, usage }

class ReminderEvent {
  const ReminderEvent(this.subscription, this.kind, this.at);
  final Subscription subscription;
  final ReminderKind kind;
  final tz.TZDateTime at;
  String get key =>
      '${subscription.id}:${kind.name}:${at.millisecondsSinceEpoch}';
}

/// A bounded rolling schedule. iOS cannot hold an unlimited future calendar.
/// Keep each subscription's next renewal, then fill remaining slots by time.
abstract final class ReminderPlan {
  static List<ReminderEvent> build({
    required Iterable<Subscription> subscriptions,
    required tz.TZDateTime now,
    required tz.Location location,
    int limit = 60,
    bool renewalsEnabled = true,
    bool usageEnabled = false,
    int renewalHour = 9,
    int renewalMinute = 0,
    int usageHour = 10,
    int usageMinute = 0,
  }) {
    if (limit <= 0) return [];
    now = tz.TZDateTime.from(now, location);
    final candidates = <ReminderEvent>[];
    final firstRenewals = <ReminderEvent>[];
    final active =
        subscriptions.where((s) => s.isActive && !s.isDeleted).toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    for (final s in active) {
      if (renewalsEnabled && s.reminderEnabled) {
        final start = DateTime(
          now.year,
          now.month,
          now.day + s.renewalReminderDays.clamp(0, 365),
        );
        var index = Recurrence.indexOnOrAfter(
          s.nextRenewalDate,
          start,
          s.recurrencePeriod,
          s.recurrenceFrequency,
        );
        var added = 0;
        while (added < limit) {
          final renewal = Recurrence.occurrence(
            s.nextRenewalDate,
            s.recurrencePeriod,
            s.recurrenceFrequency,
            index++,
          );
          final day = DateTime(
            renewal.year,
            renewal.month,
            renewal.day - s.renewalReminderDays.clamp(0, 365),
          );
          final at = tz.TZDateTime(
            location,
            day.year,
            day.month,
            day.day,
            renewalHour,
            renewalMinute,
          );
          if (!at.isAfter(now)) continue;
          final event = ReminderEvent(s, ReminderKind.renewal, at);
          if (added == 0) firstRenewals.add(event);
          candidates.add(event);
          added++;
        }
      }
      final interval = usageIntervalDays(s.usageNotificationFrequency ?? '');
      if (usageEnabled && interval != null) {
        // Anchor to the subscription's start date: reopening never postpones usage alerts.
        final anchor = s.startDate ?? s.createdAt;
        var index = Recurrence.indexOnOrAfter(anchor, now, 'Day', interval);
        var added = 0;
        while (added < limit) {
          final d = Recurrence.occurrence(anchor, 'Day', interval, index++);
          final at = tz.TZDateTime(
            location,
            d.year,
            d.month,
            d.day,
            usageHour,
            usageMinute,
          );
          if (!at.isAfter(now)) continue;
          candidates.add(ReminderEvent(s, ReminderKind.usage, at));
          added++;
        }
      }
    }
    int compare(ReminderEvent a, ReminderEvent b) {
      final date = a.at.compareTo(b.at);
      if (date != 0) return date;
      final kind = a.kind.index.compareTo(b.kind.index);
      return kind != 0 ? kind : a.key.compareTo(b.key);
    }

    firstRenewals.sort(compare);
    candidates.sort(compare);
    final selected = <String, ReminderEvent>{};
    for (final e in [...firstRenewals, ...candidates]) {
      if (selected.length == limit) break;
      selected[e.key] = e;
    }
    return selected.values.toList()..sort(compare);
  }

  static int? usageIntervalDays(String frequency) {
    final match = RegExp(
      r'^Every\s+(\d+)\s+(day|days|week|weeks)$',
      caseSensitive: false,
    ).firstMatch(frequency.trim());
    if (match == null) return null;
    final n = int.tryParse(match.group(1)!);
    if (n == null || n < 1 || n > 365) return null;
    return match.group(2)!.toLowerCase().startsWith('week') ? n * 7 : n;
  }

  /// FNV-1a instead of Dart's process-dependent String.hashCode.
  static int stableId(String key) {
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash & 0x7fffffff;
  }
}
