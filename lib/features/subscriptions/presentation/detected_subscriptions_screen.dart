import '../../settings/data/currency_provider.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../data/subscription_model.dart';
import '../application/statement_parser_service.dart';
import '../../../core/presentation/widgets/subscription_icon.dart';

class DetectedSubscriptionsScreen extends ConsumerStatefulWidget {
  final List<DetectedSubscription> subscriptions;
  final bool isDirectSubscriptionList;

  const DetectedSubscriptionsScreen({
    super.key,
    required this.subscriptions,
    this.isDirectSubscriptionList = false,
  });

  @override
  ConsumerState<DetectedSubscriptionsScreen> createState() =>
      _DetectedSubscriptionsScreenState();
}

class _DetectedSubscriptionsScreenState
    extends ConsumerState<DetectedSubscriptionsScreen> {
  late List<DetectedSubscription> _availableSubscriptions;
  String? _statementCurrency;

  @override
  void initState() {
    super.initState();
    _availableSubscriptions = List.from(widget.subscriptions);
  }

  Future<void> _onSubscriptionTap(int index) async {
    final detected = _availableSubscriptions[index];
    if (_statementCurrency == null) {
      final chosen = await showDialog<String>(
        context: context,
        builder: (dialog) => SimpleDialog(
          title: const Text('Choose the currency used in this statement'),
          children: supportedCurrencies
              .map(
                (c) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(dialog, c.code),
                  child: Text('${c.code} — ${c.countryName}'),
                ),
              )
              .toList(),
        ),
      );
      if (chosen == null || !mounted) return;
      setState(() => _statementCurrency = chosen);
    }

    // Map BillingCycle to recurrence
    String period = 'Month';
    if (detected.billingCycle == BillingCycle.yearly) period = 'Year';
    if (detected.billingCycle == BillingCycle.weekly) period = 'Week';

    final tempSubscription = Subscription.create(
      name: detected.name,
      amount: detected.amount,
      currency: _statementCurrency ?? ref.read(currencyProvider).code,
      billingCycle: detected.billingCycle,
      nextRenewalDate: detected.nextDate,
      category: 'Other',
      reminderEnabled: true,
      recurrencePeriod: period,
      recurrenceFrequency: 1,
    );

    final result = await context.push(
      '/add_subscription',
      extra: {'subscription': tempSubscription},
    );

    if (result == true) {
      setState(() {
        _availableSubscriptions.removeAt(index);
      });
    }
  }

  Widget _buildMetadataItem(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: const Color(0xFF98989D)),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF98989D),
            fontSize: 13,
            height: 1.2,
          ),
        ),
      ],
    );
  }

  Widget _buildSubscriptionCard(DetectedSubscription sub, int index) {
    final confidencePercent = (sub.confidence * 100).round();
    final confidenceColor = sub.confidence >= 0.8
        ? const Color(0xFF63E6A5)
        : const Color(0xFFFFD60A);
    final amount = NumberFormat('#,##0.00').format(sub.amount);

    return Material(
      color: const Color(0xFF1C1C1E),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _onSubscriptionTap(index),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: SubscriptionIcon(
                  name: sub.name,
                  iconCodePoint: sub.iconCodePoint,
                  colorValue: sub.colorValue,
                  size: 44,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            sub.name,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 17,
                              height: 1.25,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.chevron_right,
                            color: Color(0xFF8E8E93),
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${_statementCurrency ?? 'Amount'} $amount',
                          maxLines: 1,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 14,
                      runSpacing: 8,
                      children: [
                        _buildMetadataItem(
                          Icons.calendar_today_outlined,
                          DateFormat('MMM d, yyyy').format(sub.lastPaymentDate),
                        ),
                        _buildMetadataItem(
                          Icons.repeat_rounded,
                          widget.isDirectSubscriptionList
                              ? 'Imported list'
                              : '${sub.frequencyCount} payments',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: confidenceColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: confidenceColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        '$confidencePercent% match confidence',
                        style: TextStyle(
                          color: confidenceColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        title: Text(
          widget.isDirectSubscriptionList
              ? 'Imported ${_availableSubscriptions.length} subscriptions'
              : 'Detected ${_availableSubscriptions.length} possible services',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new,
            size: 20,
            color: Colors.white,
          ),
          onPressed: () => context.pop(),
        ),
      ),
      body: Column(
        children: [
          if (_availableSubscriptions.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: 24.0,
                horizontal: 16.0,
              ),
              child: Text(
                widget.isDirectSubscriptionList
                    ? '👇 Review each imported subscription before adding it.'
                    : '👇 Click on each item to review and add.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
          Expanded(
            child: _availableSubscriptions.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Text(
                        'No more subscription services left to add',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    itemCount: _availableSubscriptions.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final sub = _availableSubscriptions[index];
                      return _buildSubscriptionCard(sub, index);
                    },
                  ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
