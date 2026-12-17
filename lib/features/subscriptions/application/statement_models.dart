import '../data/subscription_model.dart';

class Transaction {
  final DateTime date;
  final String description;
  final double amount;

  /// True for money coming in (salary, refunds, deposits). Subscriptions are
  /// only ever detected from money going out.
  final bool isCredit;

  Transaction({
    required this.date,
    required this.description,
    required this.amount,
    this.isCredit = false,
  });

  @override
  String toString() =>
      '$date - $description - $amount${isCredit ? ' (credit)' : ''}';
}

class DetectedSubscription {
  final String name;
  final double amount;
  final BillingCycle billingCycle;

  /// Multiplier on [billingCycle]: 3 with monthly means every three months.
  final int recurrenceFrequency;
  final DateTime nextDate;
  final DateTime lastPaymentDate;
  final int frequencyCount;
  final double confidence; // 0.0 to 1.0

  /// A suggestion from a single payment (a known service or a payment marked
  /// as recurring), rather than a repeating pattern in the statement.
  final bool isPossible;
  final int? iconCodePoint;
  final int? colorValue;

  DetectedSubscription({
    required this.name,
    required this.amount,
    required this.billingCycle,
    required this.nextDate,
    required this.lastPaymentDate,
    required this.frequencyCount,
    required this.confidence,
    this.recurrenceFrequency = 1,
    this.isPossible = false,
    this.iconCodePoint,
    this.colorValue,
  });
}
