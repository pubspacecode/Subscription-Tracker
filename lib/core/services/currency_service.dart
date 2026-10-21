import 'dart:convert';
import 'package:http/http.dart' as http;
import '../database/hive_service.dart';

class CurrencyService {
  // Using a free API (e.g., exchangerate-api.com)
  // Base URL for open access endpoint
  static const String _baseUrl = 'https://open.er-api.com/v6/latest';

  Future<Map<String, double>> fetchExchangeRates(String baseCurrency) async {
    try {
      // Check cache first
      final box = HiveService.settingsBox;
      final lastFetchTime = box.get('last_exchange_rate_fetch_$baseCurrency');
      final cachedRates = box.get('exchange_rates_$baseCurrency');

      // If cached and less than 24 hours old, return cached
      if (lastFetchTime != null && cachedRates != null) {
        final lastFetch = DateTime.parse(lastFetchTime);
        if (DateTime.now().difference(lastFetch).inHours < 24) {
          return Map<String, double>.from(jsonDecode(cachedRates));
        }
      }

      // Fetch from API
      final response = await http
          .get(Uri.parse('$_baseUrl/$baseCurrency'))
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['result'] == 'success') {
          final rates = Map<String, double>.from(
            data['rates'].map((k, v) => MapEntry(k, (v as num).toDouble())),
          );

          // Cache rates
          await box.put('exchange_rates_$baseCurrency', jsonEncode(rates));
          await box.put(
            'last_exchange_rate_fetch_$baseCurrency',
            DateTime.now().toIso8601String(),
          );

          return rates;
        }
      }
      throw StateError('Exchange rates are unavailable');
    } catch (_) {
      // Return cached if available even if old
      final box = HiveService.settingsBox;
      final cachedRates = box.get('exchange_rates_$baseCurrency');
      if (cachedRates != null) {
        return Map<String, double>.from(jsonDecode(cachedRates));
      }
      return {};
    }
  }

  // Helper to convert
  double convert(
    double amount,
    String fromCurrency,
    String toCurrency,
    Map<String, double> rates,
  ) {
    if (fromCurrency == toCurrency) return amount;

    // The API returns rates relative to the base currency (which is USD in our implementation).

    // 1. Convert the 'amount' from its native currency ('fromCurrency') to the base currency (USD).
    // BaseAmount = Amount / RateOfFromCurrency
    double rateFrom = fromCurrency == 'USD'
        ? 1.0
        : rates[fromCurrency] ?? double.nan;
    double baseAmount = amount / rateFrom;

    // 2. Convert the base currency amount to the target currency ('toCurrency').
    // FinalAmount = BaseAmount * RateOfToCurrency
    double rateTo = toCurrency == 'USD' ? 1.0 : rates[toCurrency] ?? double.nan;
    if (!rateFrom.isFinite ||
        !rateTo.isFinite ||
        rateFrom <= 0 ||
        rateTo <= 0) {
      throw StateError(
        'Exchange rates are unavailable for $fromCurrency/$toCurrency',
      );
    }
    double finalAmount = baseAmount * rateTo;

    return finalAmount;
  }
}
