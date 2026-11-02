import '../data/subscription_pricing.dart';
import '../../../../core/presentation/legal_screen.dart';
import 'package:flutter/material.dart';

import '../data/premium_service.dart';

class PaywallScreen extends StatefulWidget {
  const PaywallScreen({super.key});

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  final _premium = PremiumService();
  String _selectedPlan = PremiumProducts.yearly;

  @override
  void initState() {
    super.initState();
    _premium.addListener(_onPremiumChanged);
    _premium.refreshProducts();
  }

  @override
  void dispose() {
    _premium.removeListener(_onPremiumChanged);
    super.dispose();
  }

  bool _closing = false;
  void _onPremiumChanged() {
    if (!mounted) return;
    if (_premium.isPremium) {
      if (_closing) return;
      _closing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop(true);
      });
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF09090D),
    body: SizedBox.expand(
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF171126), Color(0xFF09090D)],
            stops: [0, .42],
          ),
        ),
        child: SafeArea(
          child: AnimatedBuilder(
            animation: _premium,
            builder: (context, _) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton.filledTonal(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(false),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 188,
                    width: double.infinity,
                    child: Image.asset(
                      'assets/illustrations/premium-hero.png',
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                      cacheWidth: 1000,
                      excludeFromSemantics: true,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF9C91FF).withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(
                        color: const Color(0xFF9C91FF).withValues(alpha: .3),
                      ),
                    ),
                    child: const Text(
                      'PREMIUM PLAN',
                      style: TextStyle(
                        color: Color(0xFFBDB5FF),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Everything recurring.\nOne clear view.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 31,
                      height: 1.08,
                      letterSpacing: -.8,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Track more than three active subscriptions and keep every renewal organized in one private workspace.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      color: Color(0xFFB2AFBA),
                    ),
                  ),
                  const SizedBox(height: 24),
                  _comparisonTable(),
                  const SizedBox(height: 8),
                  const Text(
                    'Free includes core tracking and single imports. Premium adds reminders, bulk tools, and deeper insights.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF918C9A),
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (_premium.status == PremiumStoreStatus.ready) ...[
                    _planTile(PremiumProducts.yearly),
                    const SizedBox(height: 12),
                    _planTile(PremiumProducts.monthly),
                    if (_premium.productFor(PremiumProducts.lifetime) !=
                        null) ...[
                      const SizedBox(height: 12),
                      _planTile(PremiumProducts.lifetime),
                    ],
                  ] else
                    _storeMessage(),
                  if (_premium.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Text(
                        _premium.error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFFFFB86B)),
                      ),
                    ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: FilledButton(
                      onPressed:
                          _premium.status == PremiumStoreStatus.ready &&
                              !_premium.busy &&
                              _premium.purchasesConfigured
                          ? () => _premium.purchase(_selectedPlan)
                          : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF9C91FF),
                        foregroundColor: const Color(0xFF171326),
                        disabledBackgroundColor: const Color(0xFF353240),
                        disabledForegroundColor: const Color(0xFF85818E),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: Text(
                        _continueLabel(),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (!_premium.purchasesConfigured) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Secure purchase verification is not configured yet. Please try again later.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF9A96A2), fontSize: 12),
                    ),
                  ],
                  if (_premium.message != null) ...[
                    const SizedBox(height: 12),
                    Text(_premium.message!, textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 4,
                    children: [
                      TextButton(
                        onPressed:
                            _premium.busy || !_premium.purchasesConfigured
                            ? null
                            : _premium.restorePurchases,
                        child: const Text('Restore purchases'),
                      ),
                    ],
                  ),
                  const LegalLinks(),
                  const SizedBox(height: 4),
                  Text(
                    _selectedPlan == PremiumProducts.lifetime
                        ? 'One-time purchase, no renewal. Payment is charged by your store. Final price is confirmed before purchase.'
                        : 'Payment is charged by your store. Plans renew automatically until cancelled in your store account. Final prices, offers and eligibility are confirmed by the store before purchase.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF77737F),
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  String _continueLabel() {
    if (_premium.busy) return 'Processing…';
    if (_premium.status != PremiumStoreStatus.ready) return 'Plans unavailable';
    if (!_premium.purchasesConfigured) return 'Purchases unavailable';
    final product = _premium.productFor(_selectedPlan);
    if (product == null) return 'Plan unavailable';
    if (_selectedPlan == PremiumProducts.lifetime) {
      return 'Buy once · ${product.price}';
    }
    final period = _selectedPlan == PremiumProducts.yearly ? 'year' : 'month';
    return 'Continue · ${product.price}/$period';
  }

  Widget _comparisonTable() {
    const accent = Color(0xFF9C91FF);
    const rows = <(String, bool, bool, String?, String?)>[
      ('Subscription tracking', true, true, null, null),
      ('Usage reminder', true, true, null, null),
      ('Multi-currency support', true, true, null, null),
      ('Single receipt import', true, true, null, null),
      ('Renewal reminder', false, true, null, null),
      ('Multi-subscription import', false, true, null, null),
      ('Custom subscription', false, true, null, null),
      ('iCloud backup', false, true, null, null),
      ('Analytics & spending', false, true, null, null),
      ('CSV / PDF export', false, true, null, null),
      (
        'Active subscription limit',
        true,
        true,
        'Up to ${PremiumService.freeActiveSubscriptionLimit}',
        'Unlimited',
      ),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF18171E),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: .08)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(flex: 5, child: SizedBox()),
              Expanded(
                flex: 3,
                child: Text(
                  'FREE',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .58),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: .8,
                  ),
                ),
              ),
              const Expanded(
                flex: 4,
                child: Text(
                  'PREMIUM',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFFBDB5FF),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: .8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var index = 0; index < rows.length; index++) ...[
            if (index > 0) const Divider(height: 1, color: Color(0xFF2B2932)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(
                      rows[index].$1,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: _comparisonValue(
                      rows[index].$2,
                      rows[index].$4,
                      color: const Color(0xFFB5B1BD),
                      iconColor: accent,
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: _comparisonValue(
                      rows[index].$3,
                      rows[index].$5,
                      color: const Color(0xFFE7E3F1),
                      iconColor: accent,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _comparisonValue(
    bool available,
    String? detail, {
    required Color color,
    Color? iconColor,
  }) => available
      ? Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle, color: iconColor ?? color, size: 17),
            if (detail != null) ...[
              const SizedBox(height: 3),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: color,
                  fontSize: 10,
                  height: 1.1,
                  fontWeight: iconColor == null
                      ? FontWeight.normal
                      : FontWeight.w700,
                ),
              ),
            ],
          ],
        )
      : const Icon(Icons.cancel_rounded, color: Color(0xFFFF5A67), size: 17);

  Widget _planTile(String id) {
    final product = _premium.productFor(id)!;
    final selected = _selectedPlan == id;
    final annual = id == PremiumProducts.yearly;
    final lifetime = id == PremiumProducts.lifetime;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() => _selectedPlan = id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? const Color(0xFF9C91FF)
                : Colors.white.withValues(alpha: .10),
            width: selected ? 2 : 1,
          ),
          color: selected
              ? const Color(0xFF9C91FF).withValues(alpha: .10)
              : const Color(0xFF18171E),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: const Color(0xFFAAA0FF),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lifetime
                        ? 'Lifetime Premium'
                        : annual
                        ? 'Yearly Premium'
                        : 'Monthly Premium',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  if (!lifetime &&
                      SubscriptionPricing.offerDescription(product) != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        'Store offer: ${SubscriptionPricing.offerDescription(product)}',
                        style: const TextStyle(
                          color: Color(0xFFB8B2C2),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  const SizedBox(height: 3),
                  Text(
                    lifetime
                        ? '${product.price} · one-time purchase, no renewal'
                        : '${SubscriptionPricing.recurringPrice(product)} / ${annual ? 'year' : 'month'}',
                    style: const TextStyle(
                      color: Color(0xFF9C97A4),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _storeMessage() => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: const Color(0xFF18171E),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: .08)),
    ),
    child: Column(
      children: [
        if (_premium.status == PremiumStoreStatus.loading)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: CircularProgressIndicator(strokeWidth: 2.5),
          )
        else
          const Icon(
            Icons.cloud_off_outlined,
            color: Color(0xFF9C97A4),
            size: 28,
          ),
        const SizedBox(height: 8),
        Text(
          _premium.status == PremiumStoreStatus.loading
              ? 'Loading plans from the App Store…'
              : _premium.error ?? 'The store is not available on this device.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFFAAA5B1), height: 1.35),
        ),
      ],
    ),
  );
}
