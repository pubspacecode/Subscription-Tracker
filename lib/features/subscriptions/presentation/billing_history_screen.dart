import '../../../../core/scheduling/recurrence.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../settings/data/currency_provider.dart';
import '../../settings/data/exchange_rate_provider.dart';
import '../data/subscription_model.dart';

class BillingHistoryScreen extends ConsumerWidget {
  final Subscription subscription;

  const BillingHistoryScreen({super.key, required this.subscription});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedCurrency = ref.watch(currencyProvider);
    final exchangeRatesAsync = ref.watch(exchangeRateProvider);
    final currencyService = ref.watch(currencyServiceProvider);
    final rates = exchangeRatesAsync.value ?? {};

    final convertedAmount = currencyService.convert(
      subscription.amount,
      subscription.currency,
      selectedCurrency.code,
      rates,
    );

    final history = _generateBillingHistory();

    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text(
          'Estimated Billing History',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
          onPressed: () => context.pop(),
        ),
      ),
      body: history.isEmpty
          ? const Center(
              child: Text(
                'No estimated billing dates yet.',
                style: TextStyle(color: Colors.grey),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: history.length,
              separatorBuilder: (context, index) =>
                  const Divider(color: Color(0xFF2C2C2E), height: 32),
              itemBuilder: (context, index) {
                final date = history[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${DateFormat('d MMM yyyy').format(date)}\nEstimated at current price',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        NumberFormat.simpleCurrency(
                          name: selectedCurrency.code,
                        ).format(convertedAmount),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  List<DateTime> _generateBillingHistory() {
    final dates = <DateTime>[];
    final now = Recurrence.day(DateTime.now());
    final start = Recurrence.day(
      subscription.startDate ?? subscription.createdAt,
    );
    var index = Recurrence.indexOnOrAfter(
      subscription.nextRenewalDate,
      now,
      subscription.recurrencePeriod,
      subscription.recurrenceFrequency,
    );
    for (var count = 0; count < 500; count++, index--) {
      final date = Recurrence.occurrence(
        subscription.nextRenewalDate,
        subscription.recurrencePeriod,
        subscription.recurrenceFrequency,
        index,
      );
      if (date.isBefore(start)) break;
      if (!date.isAfter(now)) dates.add(date);
    }
    return dates;
  }
}
