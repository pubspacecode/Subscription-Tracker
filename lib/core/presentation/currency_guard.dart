import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:go_router/go_router.dart';
import '../database/hive_service.dart';
import '../../features/settings/data/currency_provider.dart';
import '../../features/settings/data/exchange_rate_provider.dart';

/// Do not render cross-currency totals until a valid rate exists for every record.
class CurrencyGuard extends ConsumerWidget {
  const CurrencyGuard({super.key, required this.child, required this.router});
  final Widget child;
  final GoRouter router;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final target = ref.watch(currencyProvider).code;
    final rates = ref.watch(exchangeRateProvider);
    return ListenableBuilder(
      listenable: router.routeInformationProvider,
      builder: (context, _) => ValueListenableBuilder(
        valueListenable: HiveService.subscriptionBox.listenable(),
        builder: (context, box, _) {
          final path = router.routeInformationProvider.value.uri.path;
          final monetary = {
            '/',
            '/analytics',
            '/calendar',
            '/subscription_details',
            '/billing_history',
          }.contains(path);
          final table = rates.value ?? <String, double>{};
          bool valid(String code) =>
              code == 'USD' ||
              (table[code] != null &&
                  table[code]!.isFinite &&
                  table[code]! > 0);
          final needed = box.values.where(
            (s) => !s.isDeleted && s.currency != target,
          );
          if (!monetary ||
              needed.every((s) => valid(s.currency) && valid(target))) {
            if (monetary && needed.isNotEmpty) {
              return Column(
                children: [
                  Expanded(child: child),
                  Material(
                    color: Colors.black,
                    child: SafeArea(
                      top: false,
                      child: TextButton(
                        onPressed: () => launchUrl(
                          Uri.parse('https://www.exchangerate-api.com'),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: const Text(
                          'Estimated rates by ExchangeRate-API',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }
            return child;
          }
          return Scaffold(
            appBar: AppBar(title: const Text('Exchange rates')),
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Connect to load exchange rates before viewing totals in another currency.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      if (rates.isLoading)
                        const CircularProgressIndicator()
                      else
                        FilledButton(
                          onPressed: () => ref.invalidate(exchangeRateProvider),
                          child: const Text('Retry'),
                        ),
                      TextButton(
                        onPressed: () => router.go('/settings'),
                        child: const Text('Open settings'),
                      ),
                      TextButton(
                        onPressed: () => router.push('/add'),
                        child: const Text('Add a subscription'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
