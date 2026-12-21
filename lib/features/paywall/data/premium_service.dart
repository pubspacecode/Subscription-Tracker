import 'subscription_pricing.dart';
import 'dart:convert';
import 'device_entitlements.dart';
import 'purchase_verifier.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../../core/config/dev_mode.dart';
import '../../../core/database/hive_service.dart';

/// Store product identifiers. Create products with these exact identifiers in
/// App Store Connect and Google Play Console before testing purchases.
abstract final class PremiumProducts {
  static const monthly = 'com.mb.pm.subscriptiontracker.premium.monthly';
  static const yearly = 'com.mb.pm.subscriptiontracker.premium.yearly';
  static const lifetime = 'com.mb.pm.subscriptiontracker.premium.lifetime';
  static const ids = <String>{monthly, yearly, lifetime};
  static const recurringIds = <String>{monthly, yearly};
}

enum PremiumStoreStatus { loading, ready, unavailable, error }

class PremiumService extends ChangeNotifier {
  static const freeActiveSubscriptionLimit = 3;

  PremiumService._({
    InAppPurchase? store,
    PurchaseVerifier? verifier,
    DeviceEntitlements? device,
    DateTime Function()? clock,
  }) : _storeOverride = store,
       _device = device ?? const DeviceEntitlements(),
       _verifier = verifier ?? PurchaseVerifier(),
       _clock = clock ?? DateTime.now;

  /// A separate instance with a fake store, verifier and clock, for tests.
  @visibleForTesting
  factory PremiumService.forTesting({
    required InAppPurchase store,
    required PurchaseVerifier verifier,
    DeviceEntitlements? device,
    DateTime Function()? clock,
  }) => PremiumService._(
    store: store,
    verifier: verifier,
    device: device,
    clock: clock,
  );

  static final PremiumService instance = PremiumService._();
  factory PremiumService() => instance;

  static const _entitlementKey = 'verified_premium_entitlement';
  static const evidenceKey = 'premium_purchase_evidence';
  final PurchaseVerifier _verifier;
  final DeviceEntitlements _device;
  final InAppPurchase? _storeOverride;
  final DateTime Function() _clock;
  bool _busy = false;
  bool _pending = false;
  int _verifying = 0;
  String? _message;
  bool get busy => _busy;

  /// A purchase is waiting for approval or payment (for example Ask to Buy).
  /// It does not block other actions; access unlocks when the store reports
  /// the purchase as complete.
  bool get pending => _pending;
  String? get message => _message;

  /// iPhone reads Apple's signed purchase records on the device and never
  /// contacts the verification service. Android still verifies through it.
  bool get _checksOnDevice => defaultTargetPlatform == TargetPlatform.iOS;
  bool get purchasesConfigured => _checksOnDevice || _verifier.configured;

  InAppPurchase get _store => _storeOverride ?? InAppPurchase.instance;
  final Map<String, ProductDetails> _products = {};
  StreamSubscription<List<PurchaseDetails>>? _purchaseSubscription;
  PremiumStoreStatus _status = PremiumStoreStatus.loading;
  String? _error;
  bool _initialised = false;

  PremiumStoreStatus get status => _status;
  String? get error => _error;
  Map<String, dynamic> _readMap(String key) {
    try {
      final raw = HiveService.settingsBox.get(key);
      return raw is String ? Map<String, dynamic>.from(jsonDecode(raw)) : {};
    } catch (_) {
      return {};
    }
  }

  /// True with a verified purchase, or always in developer mode.
  bool get isPremium =>
      DevMode.enabled ||
      purchasesConfigured &&
          EntitlementCache.active(
            _readMap(_entitlementKey),
            PremiumProducts.ids,
            _clock(),
          );

  List<ProductDetails> get products => PremiumProducts.ids
      .map((id) => _products[id])
      .whereType<ProductDetails>()
      .toList();
  ProductDetails? productFor(String id) => _products[id];

  Future<void> init() async {
    if (_initialised) {
      await reconcile();
      return;
    }
    _initialised = true;
    _purchaseSubscription = _store.purchaseStream.listen(
      _handlePurchaseUpdates,
      onError: (Object error) =>
          _setError('Could not receive purchase updates.'),
    );
    await refreshProducts();
    await reconcile();
    await _resyncAndroidPurchases();
  }

  /// Google refunds a purchase that is not acknowledged within three days.
  /// A purchase whose check failed (for example while the verification
  /// service was down) is left unacknowledged, so ask Google Play to report
  /// owned purchases again at launch; they are verified and acknowledged
  /// through the purchase stream. Play does this silently; the App Store
  /// redelivers unfinished transactions by itself, and its restore can ask
  /// for a sign-in, so it is not used there.
  Future<void> _resyncAndroidPurchases() async {
    if (defaultTargetPlatform != TargetPlatform.android ||
        !purchasesConfigured) {
      return;
    }
    try {
      await _store.restorePurchases().timeout(const Duration(seconds: 20));
    } catch (_) {
      // Retried at the next launch.
    }
  }

  Future<void> refreshProducts() async {
    _status = PremiumStoreStatus.loading;
    _error = null;
    notifyListeners();
    try {
      if (!await _store.isAvailable().timeout(const Duration(seconds: 10))) {
        _status = PremiumStoreStatus.unavailable;
        notifyListeners();
        return;
      }
      final response = await _store
          .queryProductDetails(PremiumProducts.ids)
          .timeout(const Duration(seconds: 10));
      _products
        ..clear()
        ..addEntries(
          response.productDetails
              .where(SubscriptionPricing.supported)
              .map((product) => MapEntry(product.id, product)),
        );
      if (response.error != null) {
        _setError(response.error!.message);
        return;
      }
      // Lifetime is an iOS-only, optional catalog item for now. Its absence
      // must not prevent the existing monthly/yearly plans from loading.
      if (PremiumProducts.recurringIds.any(
        (id) => !_products.containsKey(id),
      )) {
        _setError(
          'Subscription products are not configured in this store yet.',
        );
        return;
      }
      _status = PremiumStoreStatus.ready;
      notifyListeners();
    } catch (_) {
      _setError('Could not connect to the store. Please try again.');
    }
  }

  Future<void> purchase(String productId) async {
    final product = _products[productId];
    if (product == null) {
      _setError('This plan is not available right now.');
      return;
    }
    _error = null;
    notifyListeners();
    if (_busy) return;
    if (!purchasesConfigured) {
      _setError('Premium purchases are not available yet.');
      return;
    }
    _busy = true;
    notifyListeners();
    try {
      final started = await _store.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
      if (!started) _busy = false;
    } catch (_) {
      _busy = false;
      _setError('Could not start your purchase. No access was changed.');
    }
    notifyListeners();
  }

  Future<void> restorePurchases() async {
    if (_busy) return;
    _busy = true;
    _message = 'Checking purchases in your store account…';
    _error = null;
    notifyListeners();
    try {
      if (_checksOnDevice) {
        // The App Store may ask the person to sign in, so allow plenty of time.
        if (!await _device.sync().timeout(const Duration(minutes: 5))) {
          _message = null;
          return;
        }
        await _readDevice();
      } else {
        await _store.restorePurchases().timeout(const Duration(seconds: 20));
        await _settleVerifications();
        await reconcile();
      }
      _message = isPremium
          ? 'Premium access restored.'
          : 'No active verified purchase was found.';
    } catch (_) {
      _setError('Could not restore purchases. Please try again.');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Restored purchases arrive on the purchase stream after the restore call
  /// returns. Give them a moment to arrive, then wait for their checks.
  Future<void> _settleVerifications() async {
    await Future<void>.delayed(restoreArrivalWindow);
    var waited = Duration.zero;
    const step = Duration(milliseconds: 50);
    while (_verifying > 0 && waited < const Duration(seconds: 20)) {
      await Future<void>.delayed(step);
      waited += step;
    }
  }

  @visibleForTesting
  static Duration restoreArrivalWindow = const Duration(milliseconds: 1200);

  Future<void> reconcile() async {
    if (!purchasesConfigured) return;
    if (_checksOnDevice) {
      try {
        await _readDevice();
      } catch (_) {
        // Keep the last verified status; it is read again on the next resume.
      }
      notifyListeners();
      return;
    }
    final proofs = _readMap(evidenceKey);
    try {
      for (final proof in proofs.values) {
        if (proof is Map) await _verify(Map<String, dynamic>.from(proof));
      }
    } catch (_) {
      _message =
          'Could not check your subscription status right now. Premium stays available until your current period ends; connect to the internet to refresh it.';
    }
    notifyListeners();
  }

  Future<void> _deviceReads = Future.value();

  /// Reads one at a time: an older, slower reading must never overwrite the
  /// one that includes a purchase made in the meantime.
  Future<List<DeviceEntitlement>> _readDevice() {
    final reading = _deviceReads.then((_) => _readDeviceNow());
    _deviceReads = reading.then((_) {}, onError: (_) {});
    return reading;
  }

  Future<List<DeviceEntitlement>> _readDeviceNow() async {
    final entitlements = await _device.read(PremiumProducts.ids);
    await HiveService.settingsBox.put(
      _entitlementKey,
      jsonEncode(DeviceEntitlements.toCache(entitlements, _clock())),
    );
    return entitlements;
  }

  /// Confirms a purchase the store just reported against Apple's signed
  /// records. A new purchase can take a moment to be listed, so look again
  /// briefly. Throws when Apple has no verified record of it.
  Future<void> _confirmOnDevice(String productId, {required bool isNew}) async {
    for (var attempt = 0; ; attempt++) {
      final found = (await _readDevice()).where(
        (entitlement) => entitlement.productId == productId,
      );
      final active = found.any(
        (entitlement) => entitlement.state == DeviceEntitlementState.active,
      );
      if (active || (!isNew && found.isNotEmpty)) return;
      if (attempt == 4) {
        if (found.isNotEmpty) return;
        throw StateError('No verified purchase record.');
      }
      await Future<void>.delayed(deviceRetryDelay);
    }
  }

  @visibleForTesting
  static Duration deviceRetryDelay = const Duration(milliseconds: 500);

  Future<void> _verify(Map<String, dynamic> evidence) async {
    final entitlement = await _verifier.verify(evidence, PremiumProducts.ids);
    final productId = evidence['productId'] as String;
    final cache = EntitlementCache.update(
      _readMap(_entitlementKey),
      productId,
      entitlement,
      _clock(),
    );
    await HiveService.settingsBox.put(_entitlementKey, jsonEncode(cache));
    final proofs = _readMap(evidenceKey)..[productId] = evidence;
    await HiveService.settingsBox.put(evidenceKey, jsonEncode(proofs));
  }

  Future<void> _handlePurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (!PremiumProducts.ids.contains(purchase.productID)) continue;
      if (purchase.status == PurchaseStatus.pending) {
        _pending = true;
        _busy = false;
        _message =
            'Your purchase is waiting for approval or payment. Premium unlocks as soon as the store confirms it.';
        notifyListeners();
        continue;
      }
      _pending = false;
      _verifying++;
      try {
        if (purchase.status == PurchaseStatus.purchased ||
            purchase.status == PurchaseStatus.restored) {
          if (_checksOnDevice) {
            // Only a purchase started here is new; the App Store also
            // redelivers old renewals, which may already have ended.
            await _confirmOnDevice(purchase.productID, isNew: _busy);
          } else {
            await _verify(PurchaseVerifier.evidence(purchase));
          }
          _error = null;
          _status = PremiumStoreStatus.ready;
          _message = isPremium
              ? 'Premium access verified.'
              : 'This purchase is no longer active.';
        } else if (purchase.status == PurchaseStatus.error) {
          _setError('The purchase could not be completed. Please try again.');
        } else if (purchase.status == PurchaseStatus.canceled) {
          _message = null;
        }
        if (purchase.pendingCompletePurchase) {
          await _store.completePurchase(purchase);
        }
      } catch (_) {
        // Keep an unverified transaction unfinished so it can be retried.
        _setError(
          'Could not verify your purchase. Restore Purchases to retry.',
        );
      } finally {
        _verifying--;
        _busy = false;
        notifyListeners();
      }
    }
  }

  void _setError(String message) {
    _error = message;
    _status = PremiumStoreStatus.error;
    notifyListeners();
  }

  @override
  void dispose() {
    _purchaseSubscription?.cancel();
    super.dispose();
  }
}
