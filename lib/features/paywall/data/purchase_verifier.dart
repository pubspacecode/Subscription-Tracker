import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:in_app_purchase/in_app_purchase.dart';

class PremiumEntitlement {
  const PremiumEntitlement(this.productId, this.expiresAt);
  final String productId;

  /// Null means a verified, non-consumable lifetime purchase.
  final DateTime? expiresAt;
  bool activeAt(DateTime now) => expiresAt == null || expiresAt!.isAfter(now);
  Map<String, dynamic> toJson() => {
    'productId': productId,
    'expiresAt': expiresAt?.toUtc().toIso8601String(),
  };
  static PremiumEntitlement? parse(
    Map<String, dynamic> json,
    Set<String> products,
  ) {
    if (json['active'] == false) return null;
    final product = json['productId'];
    final expiry = DateTime.tryParse(json['expiresAt']?.toString() ?? '');
    final isLifetime =
        product == 'com.mb.pm.subscriptiontracker.premium.lifetime';
    if (product is! String ||
        !products.contains(product) ||
        (isLifetime ? json['expiresAt'] != null : expiry == null)) {
      throw const FormatException('Invalid verified subscription status');
    }
    return PremiumEntitlement(product, expiry);
  }
}

/// This endpoint must validate with Apple/Google, not echo client claims.
/// No privileged store credentials belong in a mobile binary.
class PurchaseVerifier {
  static const defaultEndpoint =
      'https://subscription-tracker-web-server.vercel.app/verify';

  PurchaseVerifier({http.Client? client, String? endpoint})
    : _client = client ?? http.Client(),
      endpoint =
          endpoint ??
          const String.fromEnvironment(
            'PURCHASE_VERIFICATION_URL',
            defaultValue: defaultEndpoint,
          );
  final http.Client _client;
  final String endpoint;
  bool get configured {
    final uri = Uri.tryParse(endpoint);
    return uri?.scheme == 'https' && (uri?.host.isNotEmpty ?? false);
  }

  Future<PremiumEntitlement?> verify(
    Map<String, dynamic> evidence,
    Set<String> products,
  ) async {
    if (!configured) {
      throw StateError('Purchase verification is not configured.');
    }
    final response = await _client
        .post(
          Uri.parse(endpoint),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(evidence),
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw StateError('Subscription verification is unavailable. Try again.');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final entitlement = PremiumEntitlement.parse(body, products);
    if (entitlement != null && entitlement.productId != evidence['productId']) {
      throw const FormatException('Product mismatch');
    }
    return entitlement;
  }

  static Map<String, dynamic> evidence(PurchaseDetails p) => {
    'productId': p.productID,
    'purchaseId': p.purchaseID,
    'source': p.verificationData.source,
    'verificationData': p.verificationData.serverVerificationData,
    'packageName': 'com.mb.pm.subscriptiontracker',
  };
}

/// Cache each product separately so an expired restored plan cannot erase a
/// different active plan. Offline access is bounded by expiry and freshness.
abstract final class EntitlementCache {
  static Map<String, dynamic> update(
    Map<String, dynamic> previous,
    String productId,
    PremiumEntitlement? entitlement,
    DateTime now,
  ) {
    final next = Map<String, dynamic>.from(previous);
    if (entitlement == null || !entitlement.activeAt(now)) {
      next.remove(productId);
    } else {
      next[productId] = {
        ...entitlement.toJson(),
        'verifiedAt': now.toUtc().toIso8601String(),
      };
    }
    return next;
  }

  static bool active(
    Map<String, dynamic> records,
    Set<String> products,
    DateTime now,
  ) {
    for (final entry in records.entries) {
      if (!products.contains(entry.key) || entry.value is! Map) continue;
      try {
        final row = Map<String, dynamic>.from(entry.value);
        final verified = DateTime.tryParse(row['verifiedAt']?.toString() ?? '');
        final entitlement = PremiumEntitlement.parse(row, products);
        if (verified != null &&
            !verified.isAfter(now) &&
            now.difference(verified) < const Duration(hours: 24) &&
            entitlement?.productId == entry.key &&
            entitlement!.activeAt(now)) {
          return true;
        }
      } catch (_) {
        /* Invalid/legacy local claims never grant access. */
      }
    }
    return false;
  }
}
