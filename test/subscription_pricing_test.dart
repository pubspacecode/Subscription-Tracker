import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:subscription_tracker/features/paywall/data/subscription_pricing.dart';

GooglePlayProductDetails plan({
  String period = 'P1M',
  RecurrenceMode mode = RecurrenceMode.infiniteRecurring,
}) => GooglePlayProductDetails.fromProductDetails(
  ProductDetailsWrapper(
    description: 'Premium',
    name: 'Premium',
    productId: 'com.mb.pm.subscriptiontracker.premium.monthly',
    productType: ProductType.subs,
    title: 'Premium',
    subscriptionOfferDetails: [
      SubscriptionOfferDetailsWrapper(
        basePlanId: 'monthly',
        offerId: 'trial',
        offerTags: [],
        offerIdToken: 'opaque-offer',
        pricingPhases: [
          const PricingPhaseWrapper(
            billingCycleCount: 1,
            billingPeriod: 'P7D',
            formattedPrice: '\$0.00',
            priceAmountMicros: 0,
            priceCurrencyCode: 'USD',
            recurrenceMode: RecurrenceMode.finiteRecurring,
          ),
          PricingPhaseWrapper(
            billingCycleCount: 0,
            billingPeriod: period,
            formattedPrice: '\$4.99',
            priceAmountMicros: 4990000,
            priceCurrencyCode: 'USD',
            recurrenceMode: mode,
          ),
        ],
      ),
    ],
  ),
).single;
void main() {
  test(
    'free trial first-phase price is not displayed as the recurring charge',
    () {
      final product = plan();
      expect(product.price, '\$0.00');
      expect(SubscriptionPricing.recurringPrice(product), '\$4.99');
      expect(
        SubscriptionPricing.offerDescription(product),
        '\$0.00 for 7 days',
      );
    },
  );
  test('prepaid or misconfigured plan period is rejected', () {
    expect(SubscriptionPricing.supported(plan()), true);
    expect(SubscriptionPricing.supported(plan(period: 'P1Y')), false);
    expect(
      SubscriptionPricing.supported(plan(mode: RecurrenceMode.nonRecurring)),
      false,
    );
  });
}
