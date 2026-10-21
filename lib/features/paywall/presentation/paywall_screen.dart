import '../data/subscription_pricing.dart';
import '../../../../core/presentation/legal_screen.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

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
    backgroundColor: const Color(0xFF1E1E1E),
    appBar: AppBar(
      leading: IconButton(
        icon: const Icon(Icons.close),
        onPressed: () => Navigator.of(context).pop(false),
      ),
      backgroundColor: Colors.transparent,
    ),
    body: SafeArea(
      child: AnimatedBuilder(
        animation: _premium,
        builder: (context, _) => SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              children: [
                const Icon(
                  Icons.workspace_premium_rounded,
                  size: 76,
                  color: Color(0xFF8F74FF),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Subscription Tracker Premium',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 27, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Track more than five active subscriptions. Choose a recurring plan below; your store confirms the final price and any eligible offers.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: Colors.grey),
                ),
                const SizedBox(height: 20),
                _feature(Icons.all_inclusive, 'Unlimited subscriptions'),
                _feature(
                  Icons.insights_outlined,
                  'Keep all your recurring expenses together',
                ),
                _feature(
                  Icons.cloud_outlined,
                  'Free tools remain available to everyone',
                ),
                const SizedBox(height: 16),
                if (_premium.status == PremiumStoreStatus.ready) ...[
                  _planTile(PremiumProducts.yearly),
                  const SizedBox(height: 12),
                  _planTile(PremiumProducts.monthly),
                ] else
                  _storeMessage(),
                const SizedBox(height: 24),
                if (_premium.error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _premium.error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.orangeAccent),
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed:
                        _premium.status == PremiumStoreStatus.ready &&
                            !_premium.busy &&
                            _premium.purchasesConfigured
                        ? () => _premium.purchase(_selectedPlan)
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6C63FF),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: const Color(0xFF3A3850),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      _premium.status == PremiumStoreStatus.ready
                          ? (_premium.busy ? 'Processing…' : 'Subscribe')
                          : 'Store unavailable',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const LegalLinks(),
                if (!_premium.purchasesConfigured)
                  const Text(
                    'Premium purchases are not available yet.',
                    textAlign: TextAlign.center,
                  ),
                if (_premium.message != null)
                  Text(_premium.message!, textAlign: TextAlign.center),
                TextButton(
                  onPressed: _premium.busy ? null : _premium.restorePurchases,
                  child: const Text('Restore Purchases'),
                ),
                TextButton(
                  onPressed: () => launchUrl(
                    LegalContent.management,
                    mode: LaunchMode.externalApplication,
                  ),
                  child: const Text('Manage subscriptions'),
                ),
                const Text(
                  'Payment is charged by your store. This subscription renews automatically until cancelled in your store account. Any offer and its eligibility are confirmed by the store before you pay.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.grey,
                    fontSize: 11,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _feature(IconData icon, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Icon(icon, color: const Color(0xFF8F74FF)),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 15))),
      ],
    ),
  );

  Widget _planTile(String id, {String? badge}) {
    final product = _premium.productFor(id)!;
    final selected = _selectedPlan == id;
    final annual = id == PremiumProducts.yearly;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => setState(() => _selectedPlan = id),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? const Color(0xFF8F74FF) : Colors.white24,
            width: selected ? 2 : 1,
          ),
          color: selected
              ? const Color(0xFF6C63FF).withValues(alpha: 0.12)
              : null,
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: const Color(0xFF8F74FF),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    annual ? 'Yearly Premium' : 'Monthly Premium',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  if (SubscriptionPricing.offerDescription(product) != null)
                    Text(
                      'Store offer: ${SubscriptionPricing.offerDescription(product)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  Text(
                    '${SubscriptionPricing.recurringPrice(product)} / ${annual ? 'year' : 'month'}',
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                ],
              ),
            ),
            if (badge != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF8F74FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _storeMessage() => Padding(
    padding: const EdgeInsets.all(20),
    child: _premium.status == PremiumStoreStatus.loading
        ? const CircularProgressIndicator()
        : Text(
            _premium.error ?? 'The store is not available on this device.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
  );
}
