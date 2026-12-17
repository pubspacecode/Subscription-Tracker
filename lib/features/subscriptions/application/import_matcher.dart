import '../data/subscription_model.dart';
import 'merchant_normalizer.dart';
import 'statement_models.dart';

/// Finds which imported suggestions the person already tracks, so importing
/// the same statement again does not offer duplicates.
abstract final class ImportMatcher {
  /// The saved subscription that [detected] duplicates, if any.
  ///
  /// Names must match after cleaning ("NETFLIX.COM" and "Netflix Family"
  /// both match "Netflix"). When the amounts are in the same currency they
  /// must also be within 25%, so two different plans from one company
  /// (iCloud 0.99 and 2.99) stay separate while a price rise still matches.
  static Subscription? existingMatch(
    DetectedSubscription detected,
    Iterable<Subscription> saved, {
    required String statementCurrency,
  }) {
    final name = _key(detected.name);
    if (name.isEmpty) return null;
    Subscription? best;
    var bestDifference = double.infinity;
    for (final subscription in saved) {
      if (subscription.isDeleted) continue;
      final other = _key(subscription.name);
      if (other.isEmpty) continue;
      final shorter = name.length <= other.length ? name : other;
      final longer = identical(shorter, name) ? other : name;
      final namesMatch =
          name == other || (shorter.length >= 4 && longer.contains(shorter));
      if (!namesMatch) continue;
      var difference = 0.0;
      if (subscription.currency == statementCurrency) {
        final larger = detected.amount > subscription.amount
            ? detected.amount
            : subscription.amount;
        difference = larger == 0
            ? 0
            : (detected.amount - subscription.amount).abs() / larger;
        if (difference > 0.25) continue;
      }
      if (difference < bestDifference) {
        best = subscription;
        bestDifference = difference;
      }
    }
    return best;
  }

  static String _key(String name) {
    final tokens = MerchantNormalizer.cleanTokens(name);
    return (tokens.isEmpty
            ? name.toLowerCase().replaceAll(RegExp(r'\s+'), '')
            : tokens.join())
        .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
  }
}
