import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';

/// Google ProductDetails.price is the FIRST phase (possibly a zero-cost trial),
/// not necessarily the recurring price. Always disclose the renewal phase.
abstract final class SubscriptionPricing {
  static List<PricingPhaseWrapper> phases(ProductDetails p) {
    if (p is! GooglePlayProductDetails || p.subscriptionIndex == null)
      return [];
    return p
        .productDetails
        .subscriptionOfferDetails![p.subscriptionIndex!]
        .pricingPhases;
  }

  static bool supported(ProductDetails p) {
    if (p is! GooglePlayProductDetails) return true;
    final values = phases(p);
    final expected = p.id.endsWith('.yearly') ? 'P1Y' : 'P1M';
    return values.isNotEmpty &&
        values.last.recurrenceMode == RecurrenceMode.infiniteRecurring &&
        values.last.billingPeriod == expected;
  }

  static String recurringPrice(ProductDetails p) =>
      phases(p).isEmpty ? p.price : phases(p).last.formattedPrice;
  static String period(String iso) {
    final match = RegExp(r'^P(\d+)([DWMY])$').firstMatch(iso);
    if (match == null) return 'the billing period shown by your store';
    final n = int.parse(match.group(1)!);
    final unit = {
      'D': 'day',
      'W': 'week',
      'M': 'month',
      'Y': 'year',
    }[match.group(2)]!;
    return '$n $unit${n == 1 ? '' : 's'}';
  }

  static String? offerDescription(ProductDetails p) {
    final values = phases(p);
    if (values.length < 2) return null;
    return values
        .take(values.length - 1)
        .map(
          (phase) => phase.billingCycleCount <= 1
              ? '${phase.formattedPrice} for ${period(phase.billingPeriod)}'
              : '${phase.formattedPrice} every ${period(phase.billingPeriod)} for ${phase.billingCycleCount} payments',
        )
        .join('; ');
  }
}
