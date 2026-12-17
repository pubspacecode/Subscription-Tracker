import '../../settings/data/currency_provider.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../data/subscription_model.dart';
import '../data/subscription_repository.dart';
import '../application/import_matcher.dart';
import '../application/statement_formats.dart';
import '../application/statement_parser_service.dart';
import '../../../core/presentation/widgets/subscription_icon.dart';

class DetectedSubscriptionsScreen extends ConsumerStatefulWidget {
  final List<DetectedSubscription> subscriptions;
  final bool isDirectSubscriptionList;

  /// Currency symbols/codes read from the imported file.
  final List<String?> currencyMarkers;

  const DetectedSubscriptionsScreen({
    super.key,
    required this.subscriptions,
    this.isDirectSubscriptionList = false,
    this.currencyMarkers = const [],
  });

  @override
  ConsumerState<DetectedSubscriptionsScreen> createState() =>
      _DetectedSubscriptionsScreenState();
}

class _DetectedSubscriptionsScreenState
    extends ConsumerState<DetectedSubscriptionsScreen> {
  late List<DetectedSubscription> _availableSubscriptions;

  /// Suggestions the person already tracks, with the saved name, including
  /// ones added from this list. They are shown but cannot be added again.
  final List<({DetectedSubscription detected, String savedName, bool addedNow})>
  _tracked = [];

  /// The file's own currency when it is clearly marked (a foreign card, an
  /// account abroad); otherwise the currency chosen during setup. It can
  /// still be changed on the add screen.
  late final String _statementCurrency;

  @override
  void initState() {
    super.initState();
    final preferred = ref.read(currencyProvider).code;
    _statementCurrency =
        StatementCurrency.detect(
          widget.currencyMarkers,
          preferredCode: preferred,
          supportedCodes: {for (final c in supportedCurrencies) c.code},
        ) ??
        preferred;
    final saved = ref
        .read(subscriptionRepositoryProvider)
        .getAllSubscriptions();
    _availableSubscriptions = [];
    for (final detected in widget.subscriptions) {
      final match = ImportMatcher.existingMatch(
        detected,
        saved,
        statementCurrency: _statementCurrency,
      );
      if (match == null) {
        _availableSubscriptions.add(detected);
      } else {
        _tracked.add((
          detected: detected,
          savedName: match.name,
          addedNow: false,
        ));
      }
    }
  }

  int get _addedNow => _tracked.where((entry) => entry.addedNow).length;

  Future<void> _onSubscriptionTap(int index) async {
    final detected = _availableSubscriptions[index];

    // Map BillingCycle to recurrence
    String period = 'Month';
    if (detected.billingCycle == BillingCycle.yearly) period = 'Year';
    if (detected.billingCycle == BillingCycle.weekly) period = 'Week';

    final tempSubscription = Subscription.create(
      name: detected.name,
      amount: detected.amount,
      currency: _statementCurrency,
      billingCycle: detected.billingCycle,
      nextRenewalDate: detected.nextDate,
      category: 'Other',
      reminderEnabled: true,
      recurrencePeriod: period,
      recurrenceFrequency: detected.recurrenceFrequency,
    );

    final result = await context.push(
      '/add_subscription',
      extra: {'subscription': tempSubscription},
    );

    if (result == true) {
      setState(() {
        _availableSubscriptions.removeAt(index);
        _tracked.insert(0, (
          detected: detected,
          savedName: detected.name,
          addedNow: true,
        ));
      });
    }
  }

  static String _paymentsLabel(int count) =>
      count == 1 ? '1 payment' : '$count payments';

  static String _cycleLabel(DetectedSubscription sub) {
    final every = sub.recurrenceFrequency;
    final unit = switch (sub.billingCycle) {
      BillingCycle.weekly => 'week',
      BillingCycle.monthly => 'month',
      BillingCycle.yearly => 'year',
    };
    return every == 1
        ? (unit == 'week' ? 'weekly' : '${unit}ly')
        : 'every $every ${unit}s';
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

  Widget _buildSubscriptionCard(
    DetectedSubscription sub,
    int index, {
    String? trackedLabel,
  }) {
    final tracked = trackedLabel != null;
    final confidencePercent = (sub.confidence * 100).round();
    final confidenceColor = sub.isPossible
        ? const Color(0xFF8E8E93)
        : sub.confidence >= 0.8
        ? const Color(0xFF63E6A5)
        : const Color(0xFFFFD60A);
    final confidenceLabel =
        trackedLabel ??
        (sub.isPossible
            ? 'Possible · check before adding'
            : '$confidencePercent% match confidence');
    final badgeColor = tracked ? const Color(0xFF63E6A5) : confidenceColor;
    final amount = NumberFormat('#,##0.00').format(sub.amount);

    return Opacity(
      opacity: tracked ? 0.6 : 1,
      child: Material(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tracked ? null : () => _onSubscriptionTap(index),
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
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              tracked
                                  ? Icons.check_circle_rounded
                                  : Icons.chevron_right,
                              color: tracked
                                  ? const Color(0xFF63E6A5)
                                  : const Color(0xFF8E8E93),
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
                            '$_statementCurrency $amount',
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
                            DateFormat(
                              'MMM d, yyyy',
                            ).format(sub.lastPaymentDate),
                          ),
                          _buildMetadataItem(
                            Icons.repeat_rounded,
                            widget.isDirectSubscriptionList
                                ? 'Imported list'
                                : '${_paymentsLabel(sub.frequencyCount)} · ${_cycleLabel(sub)}',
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
                          color: badgeColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: badgeColor.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          confidenceLabel,
                          style: TextStyle(
                            color: badgeColor,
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
      ),
    );
  }

  String _trackedLabel(
    ({DetectedSubscription detected, String savedName, bool addedNow}) entry,
  ) {
    if (entry.addedNow) return 'Added';
    return entry.savedName == entry.detected.name
        ? 'Already in your list'
        : 'Already in your list as “${entry.savedName}”';
  }

  /// Why there is nothing left to add: everything was already tracked before
  /// this import, or it has now been added.
  String get _nothingLeftMessage {
    final total = widget.subscriptions.length;
    if (_addedNow == 0) {
      return total == 1
          ? 'The subscription in this file is already in your list.'
          : 'All $total subscriptions in this file are already in your list.';
    }
    return 'Everything from this file is now in your list.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        title: Text(
          widget.isDirectSubscriptionList
              ? '${_availableSubscriptions.length} to add from your list'
              : '${_availableSubscriptions.length} to add',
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
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              _availableSubscriptions.isEmpty
                  ? _nothingLeftMessage
                  : '${widget.isDirectSubscriptionList
                            ? '👇 Review each imported subscription before adding it.\n'
                            : '👇 Click on each item to review and add.\n'}Amounts are in $_statementCurrency. You can change this when adding.',
              style: TextStyle(
                color: Colors.white,
                fontSize: _availableSubscriptions.isEmpty ? 20 : 16,
                fontWeight: _availableSubscriptions.isEmpty
                    ? FontWeight.bold
                    : FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          for (var index = 0; index < _availableSubscriptions.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildSubscriptionCard(
                _availableSubscriptions[index],
                index,
              ),
            ),
          if (_tracked.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
              child: Text(
                'Already in your list (${_tracked.length})',
                style: const TextStyle(
                  color: Color(0xFF8E8E93),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            for (final entry in _tracked)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildSubscriptionCard(
                  entry.detected,
                  -1,
                  trackedLabel: _trackedLabel(entry),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
