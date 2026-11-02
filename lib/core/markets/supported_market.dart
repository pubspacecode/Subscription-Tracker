import 'dart:ui';

class SupportedMarket {
  const SupportedMarket({
    required this.code,
    required this.name,
    this.currencyCode,
    this.currencySymbol,
  });

  final String code;
  final String name;
  final String? currencyCode;
  final String? currencySymbol;

  static const values = <SupportedMarket>[
    SupportedMarket(code: 'IN', name: 'India', currencyCode: 'INR', currencySymbol: '₹'),
    SupportedMarket(code: 'US', name: 'United States', currencyCode: 'USD', currencySymbol: r'$'),
    SupportedMarket(code: 'GB', name: 'United Kingdom', currencyCode: 'GBP', currencySymbol: '£'),
    SupportedMarket(code: 'IE', name: 'Ireland', currencyCode: 'EUR', currencySymbol: '€'),
    SupportedMarket(code: 'DE', name: 'Germany', currencyCode: 'EUR', currencySymbol: '€'),
    SupportedMarket(code: 'FR', name: 'France', currencyCode: 'EUR', currencySymbol: '€'),
    SupportedMarket(code: 'ES', name: 'Spain', currencyCode: 'EUR', currencySymbol: '€'),
    SupportedMarket(code: 'IT', name: 'Italy', currencyCode: 'EUR', currencySymbol: '€'),
    SupportedMarket(code: 'NL', name: 'Netherlands', currencyCode: 'EUR', currencySymbol: '€'),
    SupportedMarket(code: 'SE', name: 'Sweden', currencyCode: 'SEK', currencySymbol: 'kr'),
    SupportedMarket(code: 'NO', name: 'Norway', currencyCode: 'NOK', currencySymbol: 'kr'),
    SupportedMarket(code: 'DK', name: 'Denmark', currencyCode: 'DKK', currencySymbol: 'kr'),
    SupportedMarket(code: 'FI', name: 'Finland', currencyCode: 'EUR', currencySymbol: '€'),
    SupportedMarket(code: 'CA', name: 'Canada', currencyCode: 'CAD', currencySymbol: r'$'),
    SupportedMarket(code: 'AU', name: 'Australia', currencyCode: 'AUD', currencySymbol: r'$'),
    SupportedMarket(code: 'NZ', name: 'New Zealand', currencyCode: 'NZD', currencySymbol: r'$'),
    SupportedMarket(code: 'SG', name: 'Singapore', currencyCode: 'SGD', currencySymbol: r'$'),
    SupportedMarket(code: 'JP', name: 'Japan', currencyCode: 'JPY', currencySymbol: '¥'),
    SupportedMarket(code: 'KR', name: 'South Korea', currencyCode: 'KRW', currencySymbol: '₩'),
    SupportedMarket(code: 'AE', name: 'United Arab Emirates', currencyCode: 'AED', currencySymbol: 'د.إ'),
  ];

  static const other = SupportedMarket(
    code: 'OTHER',
    name: 'Worldwide services',
  );

  // Worldwide is a valid starting point for everyone, not an error/fallback
  // state for people whose country is missing from the local suggestions.
  static const selectionOptions = <SupportedMarket>[other, ...values];

  static SupportedMarket? byCode(String? code) {
    if (code == null) return null;
    for (final market in selectionOptions) {
      if (market.code == code.toUpperCase()) return market;
    }
    return null;
  }

  static SupportedMarket? get deviceSuggestion {
    final code = PlatformDispatcher.instance.locale.countryCode;
    return byCode(code);
  }
}
