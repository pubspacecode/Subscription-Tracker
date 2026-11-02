import 'package:flutter/material.dart';

import '../../features/paywall/data/premium_service.dart';
import '../../features/paywall/presentation/paywall_screen.dart';

abstract final class PremiumAccess {
  static bool get isPremium => PremiumService().isPremium;

  /// Shows the store-backed Premium screen and returns true only after the
  /// purchase has been verified and the entitlement is active.
  static Future<bool> require(BuildContext context) async {
    if (isPremium) return true;
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => const PaywallScreen(),
      ),
    );
    return isPremium;
  }
}

class PremiumFeatureGate extends StatefulWidget {
  const PremiumFeatureGate({
    super.key,
    required this.child,
    required this.title,
    required this.description,
    this.promptImmediately = false,
    this.popWhenDeclined = false,
  });

  final Widget child;
  final String title;
  final String description;
  final bool promptImmediately;
  final bool popWhenDeclined;

  @override
  State<PremiumFeatureGate> createState() => _PremiumFeatureGateState();
}

class _PremiumFeatureGateState extends State<PremiumFeatureGate> {
  bool _promptOpen = false;

  @override
  void initState() {
    super.initState();
    if (widget.promptImmediately) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _prompt());
    }
  }

  Future<void> _prompt() async {
    if (!mounted || _promptOpen || PremiumAccess.isPremium) return;
    _promptOpen = true;
    final unlocked = await PremiumAccess.require(context);
    _promptOpen = false;
    if (!mounted) return;
    if (unlocked) {
      setState(() {});
    } else if (widget.popWhenDeclined && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: PremiumService(),
    builder: (context, _) => PremiumAccess.isPremium
        ? widget.child
        : _PremiumLockedScreen(
            title: widget.title,
            description: widget.description,
            onUnlock: _prompt,
          ),
  );
}

class _PremiumLockedScreen extends StatelessWidget {
  const _PremiumLockedScreen({
    required this.title,
    required this.description,
    required this.onUnlock,
  });

  final String title;
  final String description;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF09090D),
    appBar: AppBar(
      title: Text(title),
      backgroundColor: Colors.transparent,
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.arrow_back_ios_new_rounded),
      ),
    ),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_rounded, size: 54, color: Color(0xFF9C91FF)),
            const SizedBox(height: 18),
            Text(
              '$title is part of Premium',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Text(
              description,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFAAA7B4), height: 1.45),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onUnlock,
              icon: const Icon(Icons.lock_open_rounded),
              label: const Text('Unlock Premium'),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget premiumLockIcon({double size = 17}) =>
    Icon(Icons.lock_rounded, size: size, color: const Color(0xFFBDB5FF));
