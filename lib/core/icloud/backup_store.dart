import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../database/hive_service.dart';
import '../notifications/notification_service.dart';
import '../../features/analytics/data/monthly_spend_record.dart';
import 'backup_data.dart';

/// Cross-box restore uses a durable rollback journal. It is recovered on startup
/// before seeding or rendering records if the process was interrupted.
abstract final class BackupStore {
  static const journalKey = 'interrupted_restore_rollback';
  static Future<Map<String, dynamic>> snapshot({
    bool includeImages = true,
  }) async {
    final subs = HiveService.subscriptionBox.values.toList();
    final images = <String, String>{};
    if (includeImages)
      for (final s in subs) {
        if (s.imagePath != null && await File(s.imagePath!).exists()) {
          final file = File(s.imagePath!);
          if (await file.length() <= 10 * 1024 * 1024) {
            images[s.id] = base64Encode(await file.readAsBytes());
          }
        }
      }
    return {
      'version': 4,
      'backedUpAt': DateTime.now().toIso8601String(),
      'subscriptions': subs.map((s) => s.toJson()).toList(),
      'lists': HiveService.listsBox.values.map((v) => v.toJson()).toList(),
      'categories': HiveService.categoriesBox.values
          .map((v) => v.toJson())
          .toList(),
      'paymentMethods': HiveService.paymentMethodsBox.values
          .map((v) => v.toJson())
          .toList(),
      'preferences': {
        for (final key in BackupData.preferenceKeys)
          if (HiveService.settingsBox.containsKey(key))
            key: HiveService.settingsBox.get(key),
      },
      'spendHistory': HiveService.spendHistoryBox.values
          .map(
            (v) => {
              'monthKey': v.monthKey,
              'totalSpend': v.totalSpend,
              'recordedAt': v.recordedAt.toIso8601String(),
              'currency': v.currency,
            },
          )
          .toList(),
      'images': images,
    };
  }

  static Future<void> restore(
    Map<String, dynamic> payload, {
    Future<void> Function()? beforeCommit,
  }) async {
    final incoming = BackupData.decode(payload);
    final previous = await snapshot(includeImages: false);
    await HiveService.settingsBox.put(journalKey, jsonEncode(previous));
    await HiveService.settingsBox.flush();
    try {
      await _replace(incoming, restoreImages: true);
      await beforeCommit?.call();
      await HiveService.settingsBox.delete(journalKey);
    } catch (_) {
      await _replace(BackupData.decode(previous));
      await HiveService.settingsBox.delete(journalKey);
      rethrow;
    }
    await NotificationService().refreshFromStore();
  }

  static Future<void> recover() async {
    final journal = HiveService.settingsBox.get(journalKey);
    if (journal is String) {
      await _replace(BackupData.decode(jsonDecode(journal)));
      await HiveService.settingsBox.delete(journalKey);
    }
  }

  static Future<void> _replace(
    BackupData data, {
    bool restoreImages = false,
  }) async {
    if (restoreImages) {
      final images = data.raw['images'] as Map? ?? {};
      Directory? dir;
      for (final s in data.subscriptions) {
        if (images[s.id] is String) {
          dir ??= await Directory(
            '${(await getApplicationDocumentsDirectory()).path}/subscription_images',
          ).create(recursive: true);
          final file = File('${dir.path}/${const Uuid().v4()}.img');
          await file.writeAsBytes(base64Decode(images[s.id]), flush: true);
          s.imagePath = file.path;
        } else if (s.imagePath != null && !await File(s.imagePath!).exists()) {
          s.imagePath = null;
        }
      }
    }
    await HiveService.subscriptionBox.clear();
    await HiveService.subscriptionBox.putAll({
      for (final s in data.subscriptions) s.id: s,
    });
    await HiveService.listsBox.clear();
    await HiveService.listsBox.putAll({for (final s in data.lists) s.id: s});
    await HiveService.categoriesBox.clear();
    await HiveService.categoriesBox.putAll({
      for (final s in data.categories) s.id: s,
    });
    await HiveService.paymentMethodsBox.clear();
    await HiveService.paymentMethodsBox.putAll({
      for (final s in data.paymentMethods) s.id: s,
    });
    // Only explicitly backed-up preferences are replaced. Billing evidence is never imported.
    for (final key in BackupData.preferenceKeys) {
      await HiveService.settingsBox.delete(key);
    }
    await HiveService.settingsBox.putAll(
      Map<dynamic, dynamic>.from(data.raw['preferences'] as Map? ?? {}),
    );
    await HiveService.spendHistoryBox.clear();
    for (final row in data.raw['spendHistory'] as List? ?? []) {
      final r = MonthlySpendRecord(
        monthKey: row['monthKey'],
        totalSpend: (row['totalSpend'] as num).toDouble(),
        recordedAt: DateTime.parse(row['recordedAt']),
        currency: row['currency'],
      );
      await HiveService.spendHistoryBox.put(r.monthKey, r);
    }
    await HiveService.subscriptionBox.flush();
    await HiveService.listsBox.flush();
    await HiveService.categoriesBox.flush();
    await HiveService.paymentMethodsBox.flush();
    await HiveService.spendHistoryBox.flush();
    await HiveService.settingsBox.flush();
  }
}
