import 'package:flutter/services.dart';

import 'purchase_verifier.dart';

enum DeviceEntitlementState {
  /// Apple lists the purchase as currently giving access.
  active,

  /// The paid period passed but auto-renewal is still on, so the renewal may
  /// not have reached this device yet (for example while offline).
  renewalDue,

  /// Refunded, replaced by another plan, or ended with renewal turned off.
  ended,
}

class DeviceEntitlement {
  const DeviceEntitlement(this.productId, this.state, this.expiresAt);

  final String productId;
  final DeviceEntitlementState state;

  /// Null for a lifetime purchase.
  final DateTime? expiresAt;
}

/// Purchases read on the iPhone from StoreKit 2. iOS checks Apple's signature
/// on each one; the native code drops any that fail that check.
class DeviceEntitlements {
  const DeviceEntitlements();

  static const _channel = MethodChannel(
    'com.mb.pm.subscriptiontracker/store_entitlements',
  );

  /// The known state of each product. Products never bought are absent.
  Future<List<DeviceEntitlement>> read(Set<String> productIds) async {
    final rows = await _channel
        .invokeListMethod<Object?>('read', {'productIds': productIds.toList()})
        .timeout(const Duration(seconds: 15));
    if (rows == null) throw StateError('No entitlement result.');
    return [
      for (final row in rows)
        if (row is Map && productIds.contains(row['productId']))
          DeviceEntitlement(
            row['productId'] as String,
            DeviceEntitlementState.values.byName(row['state'] as String),
            row['expiresAtMs'] == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(
                    (row['expiresAtMs'] as num).toInt(),
                    isUtc: true,
                  ),
          ),
    ];
  }

  /// Refreshes purchases from the App Store. It can ask the person to sign
  /// in, so only call it when they tap Restore. False when they cancel.
  Future<bool> sync() async =>
      await _channel.invokeMethod<bool>('sync') ?? false;

  /// The locally saved records for a fresh reading. Anything Apple no longer
  /// lists as active is dropped, so refunds take effect immediately.
  static Map<String, dynamic> toCache(
    Iterable<DeviceEntitlement> entitlements,
    DateTime now,
  ) {
    final cache = <String, dynamic>{};
    for (final entitlement in entitlements) {
      if (entitlement.state == DeviceEntitlementState.ended) continue;
      final expiry = entitlement.expiresAt;
      // Apple still grants access past the paid date during a billing grace
      // period. Hold it for a day; it is read again whenever the app opens.
      final held =
          entitlement.state == DeviceEntitlementState.active &&
          expiry != null &&
          !expiry.isAfter(now);
      final row = PremiumEntitlement(
        entitlement.productId,
        held ? now.add(const Duration(days: 1)) : expiry,
      );
      cache[entitlement.productId] = {
        ...row.toJson(),
        'verifiedAt': now.toUtc().toIso8601String(),
      };
    }
    return cache;
  }
}
