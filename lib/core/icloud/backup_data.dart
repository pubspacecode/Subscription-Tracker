import 'dart:convert';
import '../../features/subscriptions/data/subscription_model.dart';
import '../../features/settings/data/subscription_list_model.dart';
import '../../features/settings/data/category_model.dart';
import '../../features/settings/data/payment_method_model.dart';

class BackupData {
  BackupData._(
    this.subscriptions,
    this.lists,
    this.categories,
    this.paymentMethods,
    this.raw,
  );
  final List<Subscription> subscriptions;
  final List<SubscriptionList> lists;
  final List<CategoryModel> categories;
  final List<PaymentMethod> paymentMethods;
  final Map<String, dynamic> raw;
  static const preferenceKeys = {
    'preferred_currency_code',
    'notifications_enabled',
    'notification_time_hour',
    'notification_time_minute',
    'usage_notifications_enabled',
    'usage_notification_time_hour',
    'usage_notification_time_minute',
  };
  static BackupData decode(Map<String, dynamic> raw) {
    final version = raw['version'];
    if (version is! int || version < 1 || version > 4) {
      throw const FormatException('Unsupported backup version.');
    }
    if (raw['subscriptions'] is! List) {
      throw const FormatException('Missing subscription records.');
    }
    List<T> records<T>(String name, T Function(Map<String, dynamic>) parse) {
      final values = raw[name] ?? [];
      if (values is! List || values.length > 10000) {
        throw FormatException('Invalid $name records.');
      }
      return values
          .map((e) => parse(Map<String, dynamic>.from(e as Map)))
          .toList();
    }

    final subs = records('subscriptions', Subscription.fromJson);
    final lists = records('lists', SubscriptionList.fromJson);
    final cats = records('categories', CategoryModel.fromJson);
    final methods = records('paymentMethods', PaymentMethod.fromJson);
    void unique(Iterable<String> values) {
      final ids = values.toList();
      if (ids.any((id) => id.isEmpty) || ids.toSet().length != ids.length) {
        throw const FormatException('Duplicate or empty record identifiers.');
      }
    }

    unique(subs.map((s) => s.id));
    unique(lists.map((s) => s.id));
    unique(cats.map((s) => s.id));
    unique(methods.map((s) => s.id));
    for (final s in subs) {
      if (!s.amount.isFinite ||
          s.amount < 0 ||
          s.recurrenceFrequency < 1 ||
          s.recurrenceFrequency > 365 ||
          !{'Day', 'Week', 'Month', 'Year'}.contains(s.recurrencePeriod) ||
          s.renewalReminderDays < 0 ||
          s.renewalReminderDays > 365) {
        throw const FormatException('Invalid amount or recurrence in backup.');
      }
    }
    final preferences = raw['preferences'];
    if (preferences != null) {
      if (preferences is! Map) {
        throw const FormatException('Invalid preferences.');
      }
      for (final entry in preferences.entries) {
        if (!preferenceKeys.contains(entry.key)) {
          throw const FormatException('Unrecognized preference.');
        }
        final key = entry.key.toString();
        final value = entry.value;
        if (key.endsWith('enabled') && value is! bool) {
          throw const FormatException('Invalid notification preference.');
        }
        if (key.endsWith('_hour') && (value is! int || value < 0 || value > 23)) {
          throw const FormatException('Invalid alert hour.');
        }
        if (key.endsWith('_minute') &&
            (value is! int || value < 0 || value > 59)) {
          throw const FormatException('Invalid alert minute.');
        }
        if (key == 'preferred_currency_code' &&
            (value is! String || !RegExp(r'^[A-Z]{3}$').hasMatch(value))) {
          throw const FormatException('Invalid currency.');
        }
      }
    }
    if (raw['images'] != null) {
      final images = raw['images'];
      if (images is! Map) throw const FormatException('Invalid images.');
      for (final entry in images.entries) {
        if (!subs.any((s) => s.id == entry.key) ||
            entry.value is! String ||
            (entry.value as String).length > 14 * 1024 * 1024) {
          throw const FormatException('Invalid image.');
        }
        base64Decode(
          entry.value as String,
        ); // Validate before replacing any records.
      }
    }
    final history = raw['spendHistory'] ?? [];
    if (history is! List || history.length > 10000) {
      throw const FormatException('Invalid history.');
    }
    for (final row in history) {
      if (row is! Map ||
          row['monthKey'] is! String ||
          !RegExp(r'^\d{4}-\d{2}$').hasMatch(row['monthKey']) ||
          row['totalSpend'] is! num ||
          !(row['totalSpend'] as num).isFinite ||
          DateTime.tryParse(row['recordedAt']?.toString() ?? '') == null ||
          (row['currency'] != null && row['currency'] != 'USD')) {
        throw const FormatException('Invalid history record.');
      }
    }
    return BackupData._(subs, lists, cats, methods, raw);
  }
}
