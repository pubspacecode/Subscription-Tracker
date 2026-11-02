import 'dart:io';
import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:subscription_tracker/core/database/hive_service.dart';
import 'package:subscription_tracker/core/notifications/notification_service.dart';
import 'package:subscription_tracker/core/notifications/reminder_plan.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';
import 'package:timezone/data/latest_all.dart' as data;
import 'package:timezone/timezone.dart' as tz;

Subscription sub({
  String id = 'a',
  DateTime? date,
  String period = 'Month',
  int frequency = 1,
  int offset = 0,
  String? usage,
}) => Subscription.create(
  name: id,
  amount: 12,
  currency: 'USD',
  category: 'Other',
  billingCycle: BillingCycle.monthly,
  nextRenewalDate: date ?? DateTime(2026, 1, 31),
  recurrencePeriod: period,
  recurrenceFrequency: frequency,
  renewalReminderDays: offset,
  usageNotificationFrequency: usage,
);
// Subscription.create supplies an ID; use constructor roundtrip to make deterministic fixtures.
Subscription named(
  String id, {
  DateTime? date,
  String period = 'Month',
  int frequency = 1,
  int offset = 0,
  String? usage,
}) {
  final json = sub(
    id: id,
    date: date,
    period: period,
    frequency: frequency,
    offset: offset,
    usage: usage,
  ).toJson();
  json['id'] = id;
  json['createdAt'] = DateTime(2026, 1, 1).toIso8601String();
  return Subscription.fromJson(json);
}

class Recorded {
  Recorded(this.id, this.at, this.payload, this.repeat, this.mode, this.title);
  final int id;
  final tz.TZDateTime at;
  final String? payload;
  final DateTimeComponents? repeat;
  final AndroidScheduleMode mode;
  final String? title;
}

class Scheduler implements NotificationScheduler {
  final events = <Recorded>[];
  int cancellations = 0;
  bool fail = false;
  @override
  Future<void> cancel(int id) async {
    events.removeWhere((e) => e.id == id);
  }

  @override
  Future<void> cancelAll() async {
    cancellations++;
    events.clear();
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    required String? title,
    required String? body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    if (fail) throw StateError('OS unavailable');
    events.add(
      Recorded(
        id,
        scheduledDate,
        payload,
        matchDateTimeComponents,
        androidScheduleMode,
        title,
      ),
    );
  }
}

void main() {
  late tz.Location zone;
  setUpAll(() {
    data.initializeTimeZones();
    zone = tz.getLocation('Asia/Kolkata');
    tz.setLocalLocation(zone);
  });
  List<ReminderEvent> plan(
    List<Subscription> subs, {
    int limit = 6,
    bool usage = false,
    bool renewals = true,
    tz.Location? location,
    tz.TZDateTime? now,
  }) => ReminderPlan.build(
    subscriptions: subs,
    now: now ?? tz.TZDateTime(zone, 2026, 1, 1),
    location: location ?? zone,
    limit: limit,
    usageEnabled: usage,
    renewalsEnabled: renewals,
    renewalHour: 8,
    renewalMinute: 45,
  );
  test(
    'Jan 31 clamps to Feb 28 and returns to Mar 31; offsets follow each renewal',
    () {
      final dates = plan([
        named('a', offset: 3),
      ]).map((e) => '${e.at.month}/${e.at.day}').toList();
      expect(dates.take(4), ['1/28', '2/25', '3/28', '4/27']);
    },
  );
  test(
    'leap day returns in the next leap year rather than drifting to March',
    () {
      final events = plan([
        named('a', date: DateTime(2024, 2, 29), period: 'Year'),
      ]);
      expect(
        events.take(3).map((e) => '${e.at.year}/${e.at.month}/${e.at.day}'),
        ['2026/2/28', '2027/2/28', '2028/2/29'],
      );
    },
  );
  test('every two months uses original anchor through short months', () {
    expect(
      plan([
        named('a', date: DateTime(2025, 12, 31), frequency: 2),
      ]).take(3).map((e) => '${e.at.month}/${e.at.day}'),
      ['2/28', '4/30', '6/30'],
    );
  });
  test('same-day future alert kept, past or exactly-now alert skipped', () {
    final s = named('a', date: DateTime(2026, 1, 1), period: 'Day');
    final before = plan([s], now: tz.TZDateTime(zone, 2026, 1, 1, 8, 44));
    final at = plan([s], now: tz.TZDateTime(zone, 2026, 1, 1, 8, 45));
    expect(before.first.at.day, 1);
    expect(at.first.at.day, 2);
  });
  test('old anchors fast-forward without modifying the subscription', () {
    final s = named('a', date: DateTime(1990, 1, 31));
    expect(plan([s]).first.at, tz.TZDateTime(zone, 2026, 1, 31, 8, 45));
    expect(s.nextRenewalDate, DateTime(1990, 1, 31));
  });
  test('weekly custom interval crosses year boundary and offset correctly', () {
    final s = named(
      'a',
      date: DateTime(2025, 12, 30),
      period: 'Week',
      frequency: 2,
      offset: 7,
    );
    expect(plan([s]).take(3).map((e) => '${e.at.month}/${e.at.day}'), [
      '1/6',
      '1/20',
      '2/3',
    ]);
  });
  test('daily custom interval remains spaced by calendar days', () {
    final events = plan([
      named('a', date: DateTime(2026, 1, 2), period: 'Day', frequency: 3),
    ]);
    expect(events.take(3).map((e) => e.at.day), [2, 5, 8]);
  });
  test(
    'disabled global, inactive, deleted, and per-subscription opt-out excluded',
    () {
      expect(plan([named('a')], renewals: false), isEmpty);
      expect(
        plan([
          named('a')..isActive = false,
          named('b')..isDeleted = true,
          named('c')..reminderEnabled = false,
        ]),
        isEmpty,
      );
    },
  );
  test('global 60-slot budget protects next renewal across subscriptions', () {
    final events = plan(
      List.generate(8, (i) => named('s$i', usage: 'Every 1 day')),
      limit: 60,
      usage: true,
    );
    expect(events.length, 60);
    expect(
      events
          .where((e) => e.kind == ReminderKind.renewal)
          .map((e) => e.subscription.id)
          .toSet()
          .length,
      8,
    );
    expect(events.map((e) => e.key).toSet().length, 60);
  });
  test(
    'more subscriptions than budget retain earliest renewals deterministically',
    () {
      final subs = List.generate(
        80,
        (i) => named('s$i', date: DateTime(2026, 1, 2 + i)),
      );
      final events = plan(subs, limit: 60);
      expect(events.length, 60);
      expect(events.last.at.isBefore(tz.TZDateTime(zone, 2026, 3, 3)), isTrue);
      expect(
        plan(subs.reversed.toList(), limit: 60).map((e) => e.key),
        events.map((e) => e.key),
      );
    },
  );
  test('usage interval stays anchored when app is reopened', () {
    final s = named('a', usage: 'Every 2 weeks');
    final a = plan(
      [s],
      usage: true,
      renewals: false,
      now: tz.TZDateTime(zone, 2026, 1, 5),
    );
    final b = plan(
      [s],
      usage: true,
      renewals: false,
      now: tz.TZDateTime(zone, 2026, 1, 12),
    );
    expect(a.first.at, b.first.at);
    expect(a.first.at.day, 15);
  });
  test('malformed usage frequency produces no unexpected daily spam', () {
    for (final value in [
      '',
      'Never',
      'Every 0 days',
      'Every 999999999 weeks',
    ]) {
      expect(
        plan([named('a', usage: value)], usage: true, renewals: false),
        isEmpty,
      );
    }
  });
  for (final city in [
    'America/New_York',
    'Europe/London',
    'Australia/Sydney',
  ]) {
    test('DST wall clock remains 08:45 in $city across transitions', () {
      final location = tz.getLocation(city);
      final events = plan(
        [named('a', date: DateTime(2026, 1, 1), period: 'Week')],
        limit: 60,
        location: location,
        now: tz.TZDateTime(location, 2026, 1, 1),
      );
      expect(events.every((e) => e.at.hour == 8 && e.at.minute == 45), isTrue);
      expect(events.map((e) => e.at.timeZoneOffset).toSet().length, 2);
    });
  }
  test(
    'spring-forward nonexistent 02:30 alert moves forward without changing future wall times',
    () {
      final location = tz.getLocation('America/New_York');
      final events = ReminderPlan.build(
        subscriptions: [named('a', date: DateTime(2026, 3, 7), period: 'Day')],
        now: tz.TZDateTime(location, 2026, 3, 7),
        location: location,
        limit: 3,
        renewalHour: 2,
        renewalMinute: 30,
      );
      expect(events.map((e) => e.at.day), [7, 8, 9]);
      expect(events.map((e) => e.at.hour), [2, 3, 2]);
    },
  );
  test('fall-back repeated hour schedules only one alert per calendar day', () {
    final location = tz.getLocation('America/New_York');
    final events = ReminderPlan.build(
      subscriptions: [named('a', date: DateTime(2026, 10, 31), period: 'Day')],
      now: tz.TZDateTime(location, 2026, 10, 31),
      location: location,
      limit: 3,
      renewalHour: 1,
      renewalMinute: 30,
    );
    expect(events.map((e) => '${e.at.month}/${e.at.day}'), [
      '10/31',
      '11/1',
      '11/2',
    ]);
    expect(events.every((e) => e.at.hour == 1 && e.at.minute == 30), true);
  });
  test('stable IDs distinguish kind, subscription and occurrence', () {
    final keys = ['a:renewal:1', 'a:usage:1', 'b:renewal:1', 'a:renewal:2'];
    expect(keys.map(ReminderPlan.stableId).toSet().length, 4);
    expect(
      ReminderPlan.stableId('a:renewal:1'),
      ReminderPlan.stableId('a:renewal:1'),
    );
  });
  test(
    'iOS permission denied cannot be overridden by absent Android result',
    () {
      expect(
        NotificationService.permissionGranted(isIOS: true, ios: false),
        false,
      );
      expect(
        NotificationService.permissionGranted(isIOS: true, ios: null),
        false,
      );
      expect(
        NotificationService.permissionGranted(isIOS: true, ios: true),
        true,
      );
      expect(
        NotificationService.permissionGranted(isIOS: false, android: false),
        false,
      );
      expect(
        NotificationService.permissionGranted(isIOS: false, android: null),
        true,
      );
    },
  );
  group('native scheduler integration', () {
    late Directory dir;
    late Box settings;
    late Scheduler scheduler;
    late NotificationService service;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('reminder_');
      Hive.init(dir.path);
      settings = await Hive.openBox(HiveService.settingsBoxName);
      await settings.put(
        'verified_premium_entitlement',
        jsonEncode({
          'com.mb.pm.subscriptiontracker.premium.lifetime': {
            'productId': 'com.mb.pm.subscriptiontracker.premium.lifetime',
            'expiresAt': null,
            'verifiedAt': DateTime.now().toUtc().toIso8601String(),
          },
        }),
      );
      scheduler = Scheduler();
      service = NotificationService.forTesting(
        scheduler,
        clock: () => tz.TZDateTime(zone, 2026, 1, 1),
        limit: 60,
      );
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    test(
      'free plan keeps usage reminders but suppresses renewal reminders',
      () async {
        await settings.put('verified_premium_entitlement', '{}');
        await settings.put('usage_notifications_enabled', true);
        await service.rescheduleAll([named('free', usage: 'Every 1 day')]);
        expect(scheduler.events, isNotEmpty);
        expect(
          scheduler.events.every((event) => event.payload == 'free'),
          isTrue,
        );
        expect(
          scheduler.events.every((event) => event.title!.startsWith('Using ')),
          isTrue,
        );
      },
    );
    test(
      'uses one-shot dates, inexact mode, payloads, unique IDs and global capacity',
      () async {
        await settings.put('usage_notifications_enabled', true);
        await service.rescheduleAll([
          named('a', usage: 'Every 1 day'),
          named('b'),
        ]);
        expect(scheduler.events.length, 60);
        expect(
          scheduler.events.every(
            (e) =>
                e.repeat == null &&
                e.mode == AndroidScheduleMode.inexactAllowWhileIdle,
          ),
          true,
        );
        expect(scheduler.events.map((e) => e.id).toSet().length, 60);
        expect(scheduler.events.map((e) => e.payload).toSet(), {'a', 'b'});
      },
    );
    test('editing renewal dates removes every old request', () async {
      await service.rescheduleAll([named('a')]);
      await service.rescheduleAll([named('a', date: DateTime(2026, 2, 10))]);
      expect(scheduler.cancellations, 2);
      expect(scheduler.events.first.at.day, 10);
    });
    test(
      'deactivation/deletion/global disable cancel existing reminders',
      () async {
        await service.rescheduleAll([named('a')]);
        await service.rescheduleAll([named('a')..isActive = false]);
        expect(scheduler.events, isEmpty);
        await settings.put('notifications_enabled', false);
        await service.rescheduleAll([named('a')]);
        expect(scheduler.events, isEmpty);
      },
    );
    test('settings time applies to all newly scheduled requests', () async {
      await settings.put('notification_time_hour', 17);
      await settings.put('notification_time_minute', 20);
      await service.rescheduleAll([named('a')]);
      expect(
        scheduler.events.every((e) => e.at.hour == 17 && e.at.minute == 20),
        true,
      );
    });
    test('concurrent reschedules serialize; latest edit wins', () async {
      await Future.wait([
        service.rescheduleAll([named('a')]),
        service.rescheduleAll([named('b')]),
      ]);
      expect(scheduler.events.every((e) => e.payload == 'b'), true);
    });
    test('native failure surfaces and the next refresh can recover', () async {
      scheduler.fail = true;
      await expectLater(service.rescheduleAll([named('a')]), throwsStateError);
      scheduler.fail = false;
      await service.rescheduleAll([named('a')]);
      expect(scheduler.events, isNotEmpty);
    });
  });
}
