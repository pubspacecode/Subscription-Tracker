import '../../paywall/data/premium_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../../core/database/hive_service.dart';
import '../data/subscription_model.dart';
import '../data/price_record.dart';
import '../../analytics/data/spend_history_service.dart';
import '../../../core/notifications/notification_service.dart';

final subscriptionRepositoryProvider = Provider<SubscriptionRepository>((ref) {
  return SubscriptionRepository(HiveService.subscriptionBox);
});

class SubscriptionRepository {
  final Box<Subscription> _box;

  SubscriptionRepository(this._box);

  void _checkLimit(Subscription incoming) {
    if (!incoming.amount.isFinite ||
        incoming.amount < 0 ||
        incoming.name.trim().isEmpty ||
        incoming.recurrenceFrequency < 1 ||
        incoming.recurrenceFrequency > 365 ||
        !{'Day', 'Week', 'Month', 'Year'}.contains(incoming.recurrencePeriod)) {
      throw ArgumentError('Enter a valid name, amount and recurrence.');
    }
    if (incoming.isDeleted || PremiumService().isPremium) {
      return;
    }
    final existing = _box.get(incoming.id);
    if (incoming.isCustom && existing == null) {
      throw StateError('Custom subscriptions are available with Premium.');
    }
    if (!incoming.isActive) return;
    if (existing != null && existing.isActive && !existing.isDeleted) return;
    final count = getAllSubscriptions()
        .where((s) => s.isActive && s.id != incoming.id)
        .length;
    if (count >= PremiumService.freeActiveSubscriptionLimit) {
      throw StateError(
        'The free plan supports ${PremiumService.freeActiveSubscriptionLimit} active subscriptions. Deactivate an entry or choose Premium.',
      );
    }
  }

  List<Subscription> getAllSubscriptions() {
    return _box.values.where((s) => !s.isDeleted).toList();
  }

  List<Subscription> getAllHistory() {
    return _box.values.toList();
  }

  Future<void> addSubscription(Subscription subscription) async {
    _checkLimit(subscription);
    await _box.put(subscription.id, subscription);
    await NotificationService().refreshFromStore();
    await _afterWrite();
  }

  /// Updates a subscription. If the amount changed, appends the old price
  /// to priceHistory before saving.
  Future<void> updateSubscription(Subscription subscription) async {
    final existing = _box.get(subscription.id);
    if (existing != null && existing.amount != subscription.amount) {
      // Record the old price before overwriting
      final history = List<PriceRecord>.from(subscription.priceHistory ?? []);
      history.add(
        PriceRecord(
          amount: existing.amount,
          effectiveFrom:
              existing.priceEffectiveFrom ??
              existing.startDate ??
              existing.createdAt,
        ),
      );
      subscription.priceHistory = history;
      subscription.priceEffectiveFrom = DateTime.now();
    }
    _checkLimit(subscription);
    await _box.put(subscription.id, subscription);
    await NotificationService().refreshFromStore();
    await _afterWrite();
  }

  Future<void> deleteSubscription(String id) async {
    final subscription = _box.get(id);
    if (subscription != null) {
      subscription.isDeleted = true;
      await subscription.save();
      await NotificationService().refreshFromStore();
    }
    await _afterWrite();
  }

  Stream<List<Subscription>> watchSubscriptions() async* {
    yield _box.values.where((s) => !s.isDeleted).toList();
    yield* _box.watch().map(
      (_) => _box.values.where((s) => !s.isDeleted).toList(),
    );
  }

  /// Called after every write: records spend snapshot.
  Future<void> _afterWrite() async {
    final activeSubs = _box.values
        .where((s) => !s.isDeleted && s.isActive)
        .toList();
    await SpendHistoryService.record(activeSubs);
  }
}
