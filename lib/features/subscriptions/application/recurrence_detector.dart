import '../data/service_model.dart';
import '../data/subscription_model.dart';
import 'merchant_normalizer.dart';
import 'statement_models.dart';

class _Cadence {
  const _Cadence(this.days, this.tolerance, this.cycle, this.multiplier);

  final double days;
  final double tolerance;
  final BillingCycle cycle;
  final int multiplier;
}

const _cadences = [
  _Cadence(7, 1.5, BillingCycle.weekly, 1),
  _Cadence(14, 2.5, BillingCycle.weekly, 2),
  _Cadence(30.44, 4.5, BillingCycle.monthly, 1),
  _Cadence(91.31, 10, BillingCycle.monthly, 3),
  _Cadence(182.62, 15, BillingCycle.monthly, 6),
  _Cadence(365.25, 20, BillingCycle.yearly, 1),
];

class _Charge {
  _Charge(this.transaction, this.identity);

  final Transaction transaction;
  final MerchantIdentity identity;
  bool used = false;

  DateTime get date => transaction.date;
  double get amount => transaction.amount;
}

/// Finds recurring payments in money going out of an account, in the way
/// aggregation services do: group by cleaned merchant, then by similar amount,
/// then look for a regular cadence that may skip a cycle.
class RecurrenceDetector {
  RecurrenceDetector(List<ServiceModel> services)
    : _normalizer = MerchantNormalizer(services);

  final MerchantNormalizer _normalizer;

  /// Words, in several languages, that mark a payment as recurring.
  static final RegExp _recurringWords = RegExp(
    r'subscri|membership|member fee|monthly fee|recurring|autopay|auto[\s-]?pay|'
    r'auto[\s-]?debit|standing order|direct debit|e-?mandate|\bnach\b|'
    r'abonnement|\babo\b|mitgliedsbeitrag|lastschrift|prélèvement|prelevement|'
    r'\bprlv\b|domiciliaci|suscripci|cuota|assinatura|mensalidade|abbonamento|'
    r'addebito diretto|\bsdd\b|abonnemang|autogiro|betalingsservice|avtalegiro|'
    r'suoramaksu|subskrypcja|abonament|polecenie zapłaty|abonelik|'
    r'otomatik ödeme|langganan|autodebet|定期|月額|年額|サブスク|継続|'
    r'自动续费|订阅|包月|정기결제|자동이체|구독|подписка|автоплат|اشتراك',
    caseSensitive: false,
  );

  static final RegExp _annualWords = RegExp(
    r'annual|yearly|\byear\b|jahres|jährlich|anual|annuel|annuale|årlig|'
    r'roczn|yıllık|年額|年会費|年费|연간|годов',
    caseSensitive: false,
  );

  /// Cash, transfers between own accounts and card repayments are never
  /// subscriptions.
  static final RegExp _excluded = RegExp(
    r'\batm\b|cash withdrawal|cash wdl|bargeld|geldautomat|retrait|retiro|'
    r'prelievo|現金|현금|наличн|payment[\s-]*thank|thank you for (?:your )?payment|'
    r'self transfer|own account|opening balance|closing balance|'
    r'balance (?:brought|carried) forward',
    caseSensitive: false,
  );

  static bool looksRecurring(String description) =>
      _recurringWords.hasMatch(description);

  List<DetectedSubscription> detect(List<Transaction> transactions) {
    final charges = [
      for (final transaction in transactions)
        if (!transaction.isCredit &&
            transaction.amount > 0 &&
            !_excluded.hasMatch(transaction.description))
          _Charge(transaction, _normalizer.identify(transaction.description)),
    ];
    final latestDate = charges.isEmpty
        ? null
        : charges
              .map((charge) => charge.date)
              .reduce((a, b) => a.isAfter(b) ? a : b);

    final groups = <String, List<_Charge>>{};
    for (final charge in charges) {
      if (charge.identity.groupKey.isEmpty) continue;
      groups.putIfAbsent(charge.identity.groupKey, () => []).add(charge);
    }

    final detected = <DetectedSubscription>[];
    for (final group in groups.values) {
      group.sort((a, b) => a.date.compareTo(b.date));
      for (final cluster in _amountClusters(group)) {
        if (cluster.length < 2) continue;
        final series = _series(cluster, group);
        if (series != null) detected.add(series(latestDate));
      }
      final possible = _possible(group);
      if (possible != null) detected.add(possible);
    }

    detected.sort((a, b) {
      if (a.isPossible != b.isPossible) return a.isPossible ? 1 : -1;
      return b.confidence.compareTo(a.confidence);
    });
    return detected;
  }

  /// Charges of similar size. A new cluster starts when an amount is more
  /// than 15% above the smallest amount in the current cluster.
  List<List<_Charge>> _amountClusters(List<_Charge> group) {
    final byAmount = [...group]..sort((a, b) => a.amount.compareTo(b.amount));
    final clusters = <List<_Charge>>[];
    for (final charge in byAmount) {
      if (clusters.isEmpty ||
          charge.amount > clusters.last.first.amount * 1.15 + 0.01) {
        clusters.add([charge]);
      } else {
        clusters.last.add(charge);
      }
    }
    for (final cluster in clusters) {
      cluster.sort((a, b) => a.date.compareTo(b.date));
    }
    return clusters;
  }

  /// The cadence that every gap fits, allowing up to two skipped cycles, with
  /// at least half the gaps being a single cycle.
  ({_Cadence cadence, bool skipped})? _fit(List<DateTime> dates) {
    final gaps = <int>[];
    for (var index = 1; index < dates.length; index++) {
      final gap = dates[index].difference(dates[index - 1]).inDays;
      if (gap > 0) gaps.add(gap);
    }
    if (gaps.isEmpty) return null;
    for (final cadence in _cadences) {
      var fits = 0;
      var singles = 0;
      for (final gap in gaps) {
        final cycles = (gap / cadence.days).round();
        if (cycles < 1 || cycles > 3) continue;
        final allowed = cadence.tolerance * (1 + 0.5 * (cycles - 1));
        if ((gap - cycles * cadence.days).abs() > allowed) continue;
        fits++;
        if (cycles == 1) singles++;
      }
      final allowedMisses = gaps.length >= 4 ? 1 : 0;
      if (fits >= gaps.length - allowedMisses &&
          singles >= (gaps.length / 2).ceil()) {
        return (cadence: cadence, skipped: singles < fits);
      }
    }
    return null;
  }

  DetectedSubscription Function(DateTime?)? _series(
    List<_Charge> cluster,
    List<_Charge> group,
  ) {
    // Same-day duplicates add nothing to the cadence.
    final unique = <_Charge>[];
    for (final charge in cluster) {
      if (unique.isEmpty || !_sameDay(unique.last.date, charge.date)) {
        unique.add(charge);
      }
    }
    if (unique.length < 2) return null;
    final fit = _fit(unique.map((charge) => charge.date).toList());
    if (fit == null) return null;

    final identity = unique.first.identity;
    final known = identity.isKnownBrand;
    final keyword = unique.any(
      (charge) => looksRecurring(charge.transaction.description),
    );
    final latest = unique.last.amount;
    final fixedShare =
        unique
            .where((charge) => (charge.amount - latest).abs() <= latest * 0.02)
            .length /
        unique.length;
    final spread =
        (unique.map((c) => c.amount).reduce((a, b) => a > b ? a : b) -
            unique.map((c) => c.amount).reduce((a, b) => a < b ? a : b)) /
        latest;

    // Everyday spending (groceries, fuel, rides) varies in amount. Short
    // cadences and two-payment series must therefore have near-fixed prices
    // unless the merchant is a known subscription service.
    final shortCadence = fit.cadence.days < 20;
    if (!known && !keyword) {
      if (unique.length == 2 && spread > 0.03) return null;
      if (shortCadence && (unique.length < 3 || fixedShare < 0.99)) return null;
      if (unique.length >= 3 && fixedShare < 0.5) {
        // Variable monthly bills (utilities) are kept only when this
        // merchant is not also an everyday shop.
        final otherCharges = group.length - cluster.length;
        if (otherCharges > 1) return null;
      }
    }

    for (final charge in unique) {
      charge.used = true;
    }
    for (final charge in cluster) {
      charge.used = true;
    }
    final members = [...unique];
    // A price change can push later payments into a different amount
    // cluster. Pull in charges that land on the expected schedule.
    _extend(members, group, fit.cadence);

    final last = members.last;
    final cadence = fit.cadence;
    var confidence = 0.6;
    if (members.length >= 3) confidence += 0.15;
    if (members.length >= 5) confidence += 0.05;
    if (known) confidence += 0.1;
    if (keyword) confidence += 0.05;
    if (fixedShare >= 0.99) confidence += 0.08;
    if (fit.skipped) confidence -= 0.1;

    return (DateTime? latestDate) {
      var adjusted = confidence;
      // A series that stopped well before the end of the statement has
      // probably been cancelled.
      if (latestDate != null &&
          latestDate.difference(last.date).inDays > cadence.days * 2.5) {
        adjusted -= 0.25;
      }
      return DetectedSubscription(
        name: identity.displayName,
        amount: last.amount,
        billingCycle: cadence.cycle,
        recurrenceFrequency: cadence.multiplier,
        nextDate: _advance(last.date, cadence),
        lastPaymentDate: last.date,
        frequencyCount: members.length,
        confidence: adjusted.clamp(0.3, 0.98).toDouble(),
        iconCodePoint: identity.service?.iconCodePoint,
        colorValue: identity.service?.colorValue,
      );
    };
  }

  void _extend(List<_Charge> members, List<_Charge> group, _Cadence cadence) {
    bool add(DateTime expected) {
      for (final charge in group) {
        if (charge.used) continue;
        final reference = members.last.amount;
        if ((charge.amount - reference).abs() > reference * 0.4) continue;
        if ((charge.date.difference(expected).inDays).abs() <=
            cadence.tolerance) {
          charge.used = true;
          members.add(charge);
          members.sort((a, b) => a.date.compareTo(b.date));
          return true;
        }
      }
      return false;
    }

    while (add(_advance(members.last.date, cadence))) {}
    while (add(_advance(members.first.date, cadence, backwards: true))) {}
  }

  /// A suggestion from charges that do not form a pattern, when the merchant
  /// is a known service or the payment is described as recurring.
  DetectedSubscription? _possible(List<_Charge> group) {
    final leftovers = group.where((charge) => !charge.used).toList();
    if (leftovers.isEmpty) return null;
    final identity = leftovers.first.identity;
    final keyword = leftovers.any(
      (charge) => looksRecurring(charge.transaction.description),
    );
    if (!identity.isKnownBrand && !keyword) return null;
    if (identity.isStoreLike && !keyword) return null;
    // Many differently priced charges mean shopping, not a plan. A series
    // already found for this merchant also covers it.
    if (group.length != leftovers.length) return null;
    final amounts = leftovers.map((charge) => charge.amount).toSet();
    if (leftovers.length >= 3 && amounts.length > 1) return null;

    final last = leftovers.last;
    final annual = leftovers.any(
      (charge) => _annualWords.hasMatch(charge.transaction.description),
    );
    final cadence = annual ? _cadences.last : _cadences[2];
    return DetectedSubscription(
      name: identity.displayName,
      amount: last.amount,
      billingCycle: cadence.cycle,
      recurrenceFrequency: cadence.multiplier,
      nextDate: _advance(last.date, cadence),
      lastPaymentDate: last.date,
      frequencyCount: leftovers.length,
      confidence: identity.isKnownBrand ? (keyword ? 0.55 : 0.5) : 0.4,
      isPossible: true,
      iconCodePoint: identity.service?.iconCodePoint,
      colorValue: identity.service?.colorValue,
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// The next (or previous) payment date, keeping month-end anchors valid:
  /// 31 January is followed by 28/29 February, not 3 March.
  static DateTime _advance(
    DateTime date,
    _Cadence cadence, {
    bool backwards = false,
  }) {
    final direction = backwards ? -1 : 1;
    switch (cadence.cycle) {
      case BillingCycle.weekly:
        return date.add(Duration(days: 7 * cadence.multiplier * direction));
      case BillingCycle.monthly:
        return _addMonths(date, cadence.multiplier * direction);
      case BillingCycle.yearly:
        return _addMonths(date, 12 * direction);
    }
  }

  static DateTime _addMonths(DateTime date, int months) {
    final firstOfTarget = DateTime(date.year, date.month + months, 1);
    final lastDay = DateTime(
      firstOfTarget.year,
      firstOfTarget.month + 1,
      0,
    ).day;
    return DateTime(
      firstOfTarget.year,
      firstOfTarget.month,
      date.day > lastDay ? lastDay : date.day,
    );
  }
}
