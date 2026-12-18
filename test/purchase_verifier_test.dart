import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:subscription_tracker/features/paywall/data/purchase_verifier.dart';

void main() {
  test('restoring an expired plan cannot erase a different active plan', () {
    final now = DateTime.utc(2026, 10, 18);
    var cache = EntitlementCache.update(
      {},
      'yearly',
      PremiumEntitlement('yearly', DateTime.utc(2027)),
      now,
    );
    cache = EntitlementCache.update(cache, 'monthly', null, now);
    expect(EntitlementCache.active(cache, {'yearly', 'monthly'}, now), true);
    cache = EntitlementCache.update(cache, 'yearly', null, now);
    expect(EntitlementCache.active(cache, {'yearly', 'monthly'}, now), false);
  });

  const products = {
    'monthly',
    'yearly',
    'com.mb.pm.subscriptiontracker.premium.lifetime',
  };
  test('expiry ends access exactly at the boundary', () {
    final e = PremiumEntitlement('monthly', DateTime.utc(2026, 12, 1));
    expect(e.activeAt(DateTime.utc(2026, 11, 30)), true);
    expect(e.activeAt(DateTime.utc(2026, 12, 1)), false);
  });
  test('inactive/refunded response revokes entitlement', () {
    expect(PremiumEntitlement.parse({'active': false}, products), null);
  });
  test('lifetime entitlement has no expiry and stays active while cached', () {
    const lifetimeId = 'com.mb.pm.subscriptiontracker.premium.lifetime';
    final entitlement = PremiumEntitlement.parse({
      'active': true,
      'productId': lifetimeId,
    }, products)!;
    expect(entitlement.expiresAt, isNull);
    expect(entitlement.activeAt(DateTime.utc(2099)), isTrue);
    final now = DateTime.utc(2026, 10, 27);
    final cache = EntitlementCache.update({}, lifetimeId, entitlement, now);
    expect(EntitlementCache.active(cache, products, now), isTrue);
    // A lifetime purchase stays unlocked however long the device is offline.
    expect(
      EntitlementCache.active(
        cache,
        products,
        now.add(const Duration(days: 400)),
      ),
      isTrue,
    );
  });

  test('a verified plan stays active offline until its period ends', () {
    final verifiedAt = DateTime.utc(2026, 12, 1);
    final cache = EntitlementCache.update(
      {},
      'monthly',
      PremiumEntitlement('monthly', DateTime.utc(2027, 1, 1)),
      verifiedAt,
    );
    // Ten days without reaching the verification service.
    expect(
      EntitlementCache.active(cache, products, DateTime.utc(2026, 12, 11)),
      isTrue,
    );
    // A renewal that could not be checked gets a short grace period.
    expect(
      EntitlementCache.active(cache, products, DateTime.utc(2027, 1, 3)),
      isTrue,
    );
    expect(
      EntitlementCache.active(cache, products, DateTime.utc(2027, 1, 4)),
      isFalse,
    );
  });

  test('a clock set before the last verification grants nothing', () {
    final cache = EntitlementCache.update(
      {},
      'monthly',
      PremiumEntitlement('monthly', DateTime.utc(2027, 1, 1)),
      DateTime.utc(2026, 12, 1),
    );
    expect(
      EntitlementCache.active(cache, products, DateTime.utc(2026, 11, 1)),
      isFalse,
    );
  });

  test('a confirmed cancellation or refund removes access at once', () {
    final now = DateTime.utc(2026, 12, 10);
    var cache = EntitlementCache.update(
      {},
      'monthly',
      PremiumEntitlement('monthly', DateTime.utc(2027, 1, 1)),
      DateTime.utc(2026, 12, 1),
    );
    cache = EntitlementCache.update(cache, 'monthly', null, now);
    expect(EntitlementCache.active(cache, products, now), isFalse);
  });
  test('lifetime transactions revoked by Apple do not grant access', () {
    expect(
      PremiumEntitlement.parse({
        'active': false,
        'productId': 'com.mb.pm.subscriptiontracker.premium.lifetime',
      }, products),
      isNull,
    );
  });
  test(
    'missing expiry, invalid expiry and unknown product cannot grant access',
    () {
      for (final body in [
        <String, dynamic>{'productId': 'monthly'},
        {'productId': 'monthly', 'expiresAt': 'bad'},
        {'productId': 'other', 'expiresAt': '2027-01-01Z'},
      ]) {
        expect(
          () => PremiumEntitlement.parse(body, products),
          throwsFormatException,
        );
      }
    },
  );
  test('only HTTPS verification endpoints can be configured', () {
    for (final url in [
      '',
      'http://example.com',
      'file:///tmp/proof',
      'https://',
    ]) {
      expect(PurchaseVerifier(endpoint: url).configured, false);
    }
  });
  test('the deployed HTTPS verifier is the default for Xcode builds', () {
    expect(PurchaseVerifier().endpoint, PurchaseVerifier.defaultEndpoint);
    expect(PurchaseVerifier().configured, isTrue);
  });
  test(
    'server receives evidence and correct product response is accepted',
    () async {
      final v = PurchaseVerifier(
        endpoint: 'https://verify.example.com',
        client: MockClient((request) async {
          expect(jsonDecode(request.body)['verificationData'], 'opaque-proof');
          expect(request.headers['Content-Type'], 'application/json');
          return http.Response(
            jsonEncode({
              'active': true,
              'productId': 'monthly',
              'expiresAt': '2026-12-01T00:00:00Z',
            }),
            200,
          );
        }),
      );
      final result = await v.verify({
        'productId': 'monthly',
        'verificationData': 'opaque-proof',
      }, products);
      expect(result!.productId, 'monthly');
    },
  );
  test('a response for a different product is rejected', () async {
    final v = PurchaseVerifier(
      endpoint: 'https://verify.example.com',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'productId': 'yearly',
            'expiresAt': '2026-12-01T00:00:00Z',
          }),
          200,
        ),
      ),
    );
    await expectLater(
      v.verify({'productId': 'monthly'}, products),
      throwsFormatException,
    );
  });
  test('server errors do not become premium access', () async {
    final v = PurchaseVerifier(
      endpoint: 'https://verify.example.com',
      client: MockClient((_) async => http.Response('unavailable', 503)),
    );
    await expectLater(
      v.verify({'productId': 'monthly'}, products),
      throwsStateError,
    );
  });
}
