import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:subscription_tracker/core/database/hive_service.dart';
import 'package:subscription_tracker/features/paywall/data/device_entitlements.dart';
import 'package:subscription_tracker/features/paywall/data/premium_service.dart';
import 'package:subscription_tracker/features/paywall/data/purchase_verifier.dart';

/// A store that records calls and lets the test push purchase updates.
class FakeStore implements InAppPurchase {
  final updates = StreamController<List<PurchaseDetails>>.broadcast();
  final completed = <String>[];
  var restores = 0;
  List<PurchaseDetails> Function()? onRestore;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => updates.stream;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<ProductDetailsResponse> queryProductDetails(
    Set<String> identifiers,
  ) async => ProductDetailsResponse(
    productDetails: [
      for (final id in identifiers)
        ProductDetails(
          id: id,
          title: id,
          description: id,
          price: '\$1.00',
          rawPrice: 1,
          currencyCode: 'USD',
        ),
    ],
    notFoundIDs: const [],
  );

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async =>
      true;

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completed.add(purchase.productID);
  }

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    restores++;
    final restored = onRestore?.call();
    if (restored != null) {
      // Like the real stores, restored purchases arrive after the call.
      scheduleMicrotask(() => updates.add(restored));
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Stands in for Apple's on-device purchase records.
class FakeDevice extends DeviceEntitlements {
  List<DeviceEntitlement> Function() answer = () => [];
  Future<void>? gate;
  var syncs = 0;
  var syncAccepted = true;

  @override
  Future<List<DeviceEntitlement>> read(Set<String> productIds) async {
    final result = answer();
    await gate;
    return result;
  }

  @override
  Future<bool> sync() async {
    syncs++;
    return syncAccepted;
  }
}

PurchaseDetails purchase(
  String productId,
  PurchaseStatus status, {
  bool needsCompletion = true,
}) {
  final details = PurchaseDetails(
    purchaseID: 'tx-$productId',
    productID: productId,
    verificationData: PurchaseVerificationData(
      localVerificationData: 'local',
      serverVerificationData: 'server-$productId',
      source: 'app_store',
    ),
    transactionDate: '1',
    status: status,
  );
  details.pendingCompletePurchase = needsCompletion;
  return details;
}

void main() {
  late Directory directory;
  late FakeStore store;
  late DateTime now;
  // What the verification service answers; null simulates an outage.
  Map<String, dynamic>? Function(Map<String, dynamic> body) answer = (_) =>
      null;

  PremiumService service() => PremiumService.forTesting(
    store: store,
    clock: () => now,
    verifier: PurchaseVerifier(
      endpoint: 'https://verify.test/verify',
      client: MockClient((request) async {
        final reply = answer(jsonDecode(request.body) as Map<String, dynamic>);
        return reply == null
            ? http.Response('unavailable', 503)
            : http.Response(jsonEncode(reply), 200);
      }),
    ),
  );

  Map<String, dynamic> activeUntil(String productId, DateTime expiry) => {
    'active': true,
    'productId': productId,
    'expiresAt': expiry.toUtc().toIso8601String(),
  };

  Future<void> settle() async {
    // Verification saves to disk, so allow real time rather than ticks.
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('premium_');
    Hive.init(directory.path);
    await Hive.openBox(HiveService.settingsBoxName);
    store = FakeStore();
    now = DateTime.utc(2026, 12, 18, 12);
    answer = (_) => null;
    PremiumService.restoreArrivalWindow = const Duration(milliseconds: 10);
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await store.updates.close();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test(
    'a verified purchase unlocks Premium and finishes the transaction',
    () async {
      final premium = service();
      await premium.init();
      answer = (body) =>
          activeUntil(body['productId'] as String, DateTime.utc(2027, 1, 18));

      store.updates.add([
        purchase(PremiumProducts.monthly, PurchaseStatus.purchased),
      ]);
      await settle();

      expect(premium.isPremium, isTrue);
      expect(premium.busy, isFalse);
      expect(store.completed, [PremiumProducts.monthly]);
    },
  );

  test(
    'a purchase that cannot be verified stays locked and unfinished',
    () async {
      final premium = service();
      await premium.init();

      store.updates.add([
        purchase(PremiumProducts.yearly, PurchaseStatus.purchased),
      ]);
      await settle();

      expect(premium.isPremium, isFalse);
      expect(premium.error, contains('Restore Purchases'));
      // Left unfinished so the store delivers it again for another check.
      expect(store.completed, isEmpty);
      expect(premium.busy, isFalse);
    },
  );

  test('the service saying a purchase is inactive does not unlock', () async {
    final premium = service();
    await premium.init();
    answer = (_) => {'active': false};

    store.updates.add([
      purchase(PremiumProducts.monthly, PurchaseStatus.purchased),
    ]);
    await settle();

    expect(premium.isPremium, isFalse);
    expect(premium.message, 'This purchase is no longer active.');
    expect(store.completed, [PremiumProducts.monthly]);
  });

  test('a pending purchase does not lock the paywall', () async {
    final premium = service();
    await premium.init();

    store.updates.add([
      purchase(PremiumProducts.monthly, PurchaseStatus.pending),
    ]);
    await settle();

    expect(premium.pending, isTrue);
    expect(premium.busy, isFalse);
    expect(premium.message, contains('waiting for approval'));
    expect(premium.isPremium, isFalse);

    // Approval arrives later.
    answer = (body) =>
        activeUntil(body['productId'] as String, DateTime.utc(2027, 1, 18));
    store.updates.add([
      purchase(PremiumProducts.monthly, PurchaseStatus.purchased),
    ]);
    await settle();
    expect(premium.pending, isFalse);
    expect(premium.isPremium, isTrue);
  });

  test('a cancelled purchase sheet changes nothing', () async {
    final premium = service();
    await premium.init();

    store.updates.add([
      purchase(PremiumProducts.monthly, PurchaseStatus.canceled),
    ]);
    await settle();

    expect(premium.isPremium, isFalse);
    expect(premium.busy, isFalse);
    expect(premium.error, isNull);
    expect(store.completed, [PremiumProducts.monthly]);
  });

  test('a failed purchase shows an error and unlocks nothing', () async {
    final premium = service();
    await premium.init();

    store.updates.add([
      purchase(PremiumProducts.monthly, PurchaseStatus.error),
    ]);
    await settle();

    expect(premium.isPremium, isFalse);
    expect(premium.error, contains('could not be completed'));
    expect(premium.busy, isFalse);
  });

  test('purchases of other products are ignored', () async {
    final premium = service();
    await premium.init();
    answer = (body) =>
        activeUntil(PremiumProducts.monthly, DateTime.utc(2027, 1, 18));

    store.updates.add([
      purchase('com.other.app.coins', PurchaseStatus.purchased),
    ]);
    await settle();

    expect(premium.isPremium, isFalse);
    expect(store.completed, isEmpty);
  });

  test(
    'restore reports the restored plan, not an early "nothing found"',
    () async {
      final premium = service();
      await premium.init();
      answer = (body) =>
          activeUntil(body['productId'] as String, DateTime.utc(2027, 6, 1));
      store.onRestore = () => [
        purchase(PremiumProducts.yearly, PurchaseStatus.restored),
      ];

      await premium.restorePurchases();

      expect(premium.isPremium, isTrue);
      expect(premium.message, 'Premium access restored.');
      expect(premium.busy, isFalse);
    },
  );

  test('restore with nothing to restore says so', () async {
    final premium = service();
    await premium.init();

    await premium.restorePurchases();

    expect(premium.isPremium, isFalse);
    expect(premium.message, 'No active verified purchase was found.');
  });

  test('Premium survives an outage of the verification service', () async {
    final premium = service();
    await premium.init();
    answer = (body) =>
        activeUntil(body['productId'] as String, DateTime.utc(2027, 1, 18));
    store.updates.add([
      purchase(PremiumProducts.monthly, PurchaseStatus.purchased),
    ]);
    await settle();
    expect(premium.isPremium, isTrue);

    // A week later the service is down when the app reopens.
    now = now.add(const Duration(days: 7));
    answer = (_) => null;
    await premium.reconcile();

    expect(premium.isPremium, isTrue);
    expect(premium.message, contains('Premium stays available'));
  });

  test('a refund reported at the next check removes Premium', () async {
    final premium = service();
    await premium.init();
    answer = (body) =>
        activeUntil(body['productId'] as String, DateTime.utc(2027, 1, 18));
    store.updates.add([
      purchase(PremiumProducts.monthly, PurchaseStatus.purchased),
    ]);
    await settle();
    expect(premium.isPremium, isTrue);

    answer = (_) => {'active': false};
    await premium.reconcile();

    expect(premium.isPremium, isFalse);
  });

  test('a renewal is picked up at the next check', () async {
    final premium = service();
    await premium.init();
    answer = (body) =>
        activeUntil(body['productId'] as String, DateTime.utc(2027, 1, 18));
    store.updates.add([
      purchase(PremiumProducts.monthly, PurchaseStatus.purchased),
    ]);
    await settle();

    // Past the first period and the grace days, after a renewal.
    now = DateTime.utc(2027, 1, 25);
    answer = (body) =>
        activeUntil(body['productId'] as String, DateTime.utc(2027, 2, 18));
    await premium.reconcile();

    expect(premium.isPremium, isTrue);
  });

  test(
    'an expired plan that could not be rechecked ends after the grace',
    () async {
      final premium = service();
      await premium.init();
      answer = (body) =>
          activeUntil(body['productId'] as String, DateTime.utc(2027, 1, 18));
      store.updates.add([
        purchase(PremiumProducts.monthly, PurchaseStatus.purchased),
      ]);
      await settle();

      answer = (_) => null;
      now = DateTime.utc(2027, 1, 20);
      expect(premium.isPremium, isTrue);
      now = DateTime.utc(2027, 1, 22);
      expect(premium.isPremium, isFalse);
    },
  );

  test('Android asks Google Play for owned purchases at launch', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await service().init();
    expect(store.restores, 1);
  });

  group('iPhone checks purchases on the device', () {
    late FakeDevice device;
    late int serverCalls;

    PremiumService phone() => PremiumService.forTesting(
      store: store,
      clock: () => now,
      device: device,
      verifier: PurchaseVerifier(
        endpoint: 'https://verify.test/verify',
        client: MockClient((_) async {
          serverCalls++;
          return http.Response('unavailable', 503);
        }),
      ),
    );

    DeviceEntitlement plan(
      String id,
      DeviceEntitlementState state, [
      DateTime? expiry,
    ]) => DeviceEntitlement(id, state, expiry);

    final monthly = plan(
      PremiumProducts.monthly,
      DeviceEntitlementState.active,
      DateTime.utc(2027, 1, 18),
    );

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      PremiumService.deviceRetryDelay = Duration.zero;
      device = FakeDevice();
      serverCalls = 0;
    });

    test('a purchase unlocks without contacting any server', () async {
      final premium = phone();
      await premium.init();
      expect(premium.isPremium, isFalse);

      device.answer = () => [monthly];
      store.updates.add([
        purchase(PremiumProducts.monthly, PurchaseStatus.purchased),
      ]);
      await settle();

      expect(premium.isPremium, isTrue);
      expect(store.completed, [PremiumProducts.monthly]);
      expect(serverCalls, 0);
      expect(store.restores, 0);
      expect(device.syncs, 0);
    });

    test('a purchase Apple has no signed record of stays locked', () async {
      final premium = phone();
      await premium.init();
      store.updates.add([
        purchase(PremiumProducts.monthly, PurchaseStatus.purchased),
      ]);
      await settle();
      expect(premium.isPremium, isFalse);
      expect(premium.error, contains('Restore Purchases'));
      expect(store.completed, isEmpty);
    });

    test('a purchase that is listed a moment later still unlocks', () async {
      final premium = phone();
      await premium.init();
      var reads = 0;
      device.answer = () => ++reads < 3 ? [] : [monthly];
      store.updates.add([
        purchase(PremiumProducts.monthly, PurchaseStatus.purchased),
      ]);
      await settle();
      expect(premium.isPremium, isTrue);
    });

    test(
      'an old renewal redelivered after the plan ended is finished',
      () async {
        final premium = phone();
        await premium.init();
        device.answer = () => [
          plan(
            PremiumProducts.monthly,
            DeviceEntitlementState.ended,
            DateTime.utc(2026, 11, 1),
          ),
        ];
        store.updates.add([
          purchase(PremiumProducts.monthly, PurchaseStatus.purchased),
        ]);
        await settle();
        expect(premium.isPremium, isFalse);
        // Left unfinished it would block buying the plan again.
        expect(store.completed, [PremiumProducts.monthly]);
      },
    );

    test('lifetime stays unlocked and a refund removes it', () async {
      device.answer = () => [
        plan(PremiumProducts.lifetime, DeviceEntitlementState.active),
      ];
      final premium = phone();
      await premium.init();
      now = now.add(const Duration(days: 900));
      expect(premium.isPremium, isTrue);

      device.answer = () => [
        plan(PremiumProducts.lifetime, DeviceEntitlementState.ended),
      ];
      await premium.reconcile();
      expect(premium.isPremium, isFalse);
    });

    test('switching to yearly keeps Premium', () async {
      device.answer = () => [monthly];
      final premium = phone();
      await premium.init();
      device.answer = () => [
        plan(PremiumProducts.monthly, DeviceEntitlementState.ended),
        plan(
          PremiumProducts.yearly,
          DeviceEntitlementState.active,
          DateTime.utc(2027, 12, 18),
        ),
      ];
      await premium.reconcile();
      expect(premium.isPremium, isTrue);
    });

    test(
      'a renewal due while offline gets three days, a cancelled plan none',
      () async {
        now = DateTime.utc(2027, 1, 19);
        device.answer = () => [
          plan(
            PremiumProducts.monthly,
            DeviceEntitlementState.renewalDue,
            DateTime.utc(2027, 1, 18),
          ),
        ];
        final premium = phone();
        await premium.init();
        expect(premium.isPremium, isTrue);
        now = DateTime.utc(2027, 1, 22);
        await premium.reconcile();
        expect(premium.isPremium, isFalse);

        now = DateTime.utc(2027, 1, 19);
        device.answer = () => [
          plan(
            PremiumProducts.monthly,
            DeviceEntitlementState.ended,
            DateTime.utc(2027, 1, 18),
          ),
        ];
        await premium.reconcile();
        expect(premium.isPremium, isFalse);
      },
    );

    test('Apple billing grace keeps Premium past the paid date', () async {
      now = DateTime.utc(2027, 1, 28);
      device.answer = () => [monthly];
      final premium = phone();
      await premium.init();
      expect(premium.isPremium, isTrue);
    });

    test('a failed reading keeps the last verified status', () async {
      device.answer = () => [monthly];
      final premium = phone();
      await premium.init();
      device.answer = () => throw StateError('unavailable');
      await premium.reconcile();
      expect(premium.isPremium, isTrue);
    });

    test('a slow older reading cannot undo a new purchase', () async {
      final premium = phone();
      await premium.init();
      final slow = Completer<void>();
      device.gate = slow.future;
      final resume = premium.reconcile();
      await settle();
      device
        ..gate = null
        ..answer = () => [monthly];
      store.updates.add([
        purchase(PremiumProducts.monthly, PurchaseStatus.purchased),
      ]);
      await settle();
      slow.complete();
      await resume;
      await settle();
      expect(premium.isPremium, isTrue);
    });

    test('Restore syncs with Apple and reports the result', () async {
      final premium = phone();
      await premium.init();
      await premium.restorePurchases();
      expect(premium.message, 'No active verified purchase was found.');

      device.answer = () => [monthly];
      await premium.restorePurchases();
      expect(device.syncs, 2);
      expect(premium.isPremium, isTrue);
      expect(premium.message, 'Premium access restored.');
    });

    test('cancelling the Restore sign-in shows nothing', () async {
      final premium = phone();
      await premium.init();
      device.syncAccepted = false;
      await premium.restorePurchases();
      expect(premium.message, isNull);
      expect(premium.error, isNull);
      expect(premium.busy, isFalse);
    });
  });
}
