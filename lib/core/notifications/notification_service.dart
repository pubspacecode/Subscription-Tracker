import 'package:intl/intl.dart';
import '../scheduling/recurrence.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../database/hive_service.dart';
import '../../features/subscriptions/data/subscription_model.dart';
import '../../features/paywall/data/premium_service.dart';
import 'notification_channels.dart';
import 'reminder_plan.dart';

abstract interface class NotificationScheduler {
  Future<void> zonedSchedule({
    required int id,
    required String? title,
    required String? body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  });
  Future<void> cancel(int id);
  Future<void> cancelAll();
}

class PluginNotificationScheduler implements NotificationScheduler {
  PluginNotificationScheduler(this.plugin);
  final FlutterLocalNotificationsPlugin plugin;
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
  }) => plugin.zonedSchedule(
    id: id,
    title: title,
    body: body,
    scheduledDate: scheduledDate,
    notificationDetails: notificationDetails,
    androidScheduleMode: androidScheduleMode,
    payload: payload,
    matchDateTimeComponents: matchDateTimeComponents,
  );
  @override
  Future<void> cancel(int id) => plugin.cancel(id: id);
  @override
  Future<void> cancelAll() => plugin.cancelAll();
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal() {
    _scheduler = PluginNotificationScheduler(flutterLocalNotificationsPlugin);
  }
  NotificationService.forTesting(
    this._scheduler, {
    DateTime Function()? clock,
    this.limit = 60,
  }) : _clock = clock;
  final flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
  final warning = ValueNotifier<String?>(null);
  final tappedSubscription = ValueNotifier<String?>(null);
  late NotificationScheduler _scheduler;
  DateTime Function()? _clock;
  int limit = 60;
  bool _initialized = false;
  Future<void> _queue = Future.value();

  Future<void>? _initializing;
  Future<void> init() =>
      _initializing ??= _initialize().catchError((Object error) {
        _initializing = null;
        throw error;
      });
  Future<void> _initialize() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    await updateTimeZone();
    limit = Platform.isIOS ? 60 : 450;
    await flutterLocalNotificationsPlugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        iOS: DarwinInitializationSettings(
          requestSoundPermission: false,
          requestBadgePermission: false,
          requestAlertPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        tappedSubscription.value = r.payload;
      },
    );
    final launch = await flutterLocalNotificationsPlugin
        .getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      tappedSubscription.value = launch!.notificationResponse?.payload;
    }
    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(NotificationChannels.subscriptionChannel);
    _initialized = true;
  }

  Future<void> updateTimeZone() async {
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      /* Retain the previous zone if unavailable. */
    }
  }

  static bool permissionGranted({
    required bool isIOS,
    bool? android,
    bool? ios,
  }) => isIOS ? (ios ?? false) : (android ?? true);
  Future<bool> requestPermissions() async {
    if (Platform.isIOS) {
      final granted = await flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
      if (granted == true) warning.value = null;
      if (granted != true) {
        warning.value =
            'Notifications are disabled on this device. Enable them in device Settings to receive reminders.';
      }
      return permissionGranted(isIOS: true, ios: granted);
    }
    final granted = await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    if (granted != false) warning.value = null;
    if (granted == false) {
      warning.value =
          'Notifications are disabled on this device. Enable them in device Settings to receive reminders.';
    }
    return permissionGranted(isIOS: false, android: granted);
  }

  /// A scheduling problem must not undo a successful data save.
  Future<void> refreshFromStore() async {
    try {
      await rescheduleAll(HiveService.subscriptionBox.values.toList());
      final bool enabled;
      if (Platform.isIOS) {
        enabled =
            (await flutterLocalNotificationsPlugin
                    .resolvePlatformSpecificImplementation<
                      IOSFlutterLocalNotificationsPlugin
                    >()
                    ?.checkPermissions())
                ?.isEnabled ??
            false;
      } else {
        enabled =
            await flutterLocalNotificationsPlugin
                .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin
                >()
                ?.areNotificationsEnabled() ??
            false;
      }
      warning.value = enabled
          ? null
          : 'Notifications are disabled on this device. Enable them in device Settings to receive reminders.';
    } catch (_) {
      warning.value =
          'Your data is saved, but reminders could not be updated. Open notification settings and try again.';
    }
  }

  /// The renewal reminder text, with the amount in its currency's own
  /// format (no decimals for yen or won).
  static String renewalMessage(Subscription s) {
    String amount;
    try {
      amount = NumberFormat.simpleCurrency(name: s.currency).format(s.amount);
    } catch (_) {
      amount = '${s.currency} ${s.amount.toStringAsFixed(2)}';
    }
    return 'Your ${s.name} subscription renews soon for $amount.';
  }

  Future<void> rescheduleAll(List<Subscription> subscriptions) {
    final copy = subscriptions
        .map((s) => Subscription.fromJson(s.toJson()))
        .toList();
    final operation = _queue
        .catchError((Object _) {})
        .then((_) => _replace(copy));
    _queue = operation;
    return operation;
  }

  Future<void> _replace(List<Subscription> subscriptions) async {
    final box = HiveService.settingsBox;
    final now = tz.TZDateTime.from(_clock?.call() ?? DateTime.now(), tz.local);
    final events = ReminderPlan.build(
      subscriptions: subscriptions,
      now: now,
      location: tz.local,
      limit: limit,
      renewalsEnabled:
          box.get('notifications_enabled', defaultValue: true) &&
          PremiumService().isPremium,
      usageEnabled: box.get('usage_notifications_enabled', defaultValue: false),
      renewalHour: box.get('notification_time_hour', defaultValue: 9),
      renewalMinute: box.get('notification_time_minute', defaultValue: 0),
      usageHour: box.get('usage_notification_time_hour', defaultValue: 10),
      usageMinute: box.get('usage_notification_time_minute', defaultValue: 0),
    );
    await _scheduler.cancelAll();
    final ids = <int>{};
    for (final event in events) {
      var id = ReminderPlan.stableId(event.key);
      while (!ids.add(id)) {
        id = (id + 1) & 0x7fffffff;
      }
      final s = event.subscription;
      await _scheduler.zonedSchedule(
        id: id,
        title: event.kind == ReminderKind.renewal
            ? 'Upcoming Renewal: ${s.name}'
            : 'Using ${s.name}?',
        body: event.kind == ReminderKind.renewal
            ? renewalMessage(s)
            : 'Review whether you are getting value from ${s.name}.',
        scheduledDate: event.at,
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: s.id,
      );
    }
    await box.put(
      'reminder_schedule_until',
      events.isEmpty ? null : events.last.at.toIso8601String(),
    );
    await box.put('reminder_schedule_count', events.length);
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      NotificationChannels.subscriptionRemindersId,
      NotificationChannels.subscriptionRemindersName,
      channelDescription: NotificationChannels.subscriptionRemindersDescription,
      icon: 'ic_notification',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );
  Future<void> showTestNotification() => flutterLocalNotificationsPlugin.show(
    id: 2147483647,
    title: 'Subscription Tracker',
    body: 'Notifications are enabled on this device.',
    notificationDetails: _details,
  );
  Future<void> cancelNotification(int id) => _scheduler.cancel(id);
  Future<void> cancelSubscriptionNotifications(String id) => refreshFromStore();
  Future<void> rescheduleSub(Subscription s) => refreshFromStore();
  int getIdFromUuid(String uuid) => ReminderPlan.stableId(uuid);
  static int usageIntervalDays(String frequency) =>
      ReminderPlan.usageIntervalDays(frequency) ?? 1;
  static DateTime nextFutureRenewalReminder({
    required DateTime nextRenewalDate,
    required int reminderDaysBefore,
    required int recurrenceFrequency,
    required String recurrencePeriod,
    required int alertHour,
    required int alertMinute,
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();
    final offset = reminderDaysBefore.clamp(0, 365);
    var index = Recurrence.indexOnOrAfter(
      nextRenewalDate,
      DateTime(reference.year, reference.month, reference.day + offset),
      recurrencePeriod,
      recurrenceFrequency,
    );
    while (true) {
      final d = Recurrence.occurrence(
        nextRenewalDate,
        recurrencePeriod,
        recurrenceFrequency,
        index++,
      );
      final alert = DateTime(
        d.year,
        d.month,
        d.day - offset,
        alertHour,
        alertMinute,
      );
      if (alert.isAfter(reference)) return alert;
    }
  }
}
