import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/hive_service.dart';

class Currency {
  final String code;
  final String symbol;
  final String countryName;

  const Currency(this.code, this.symbol, this.countryName);
}

const List<Currency> supportedCurrencies = [
  Currency('USD', '\$', 'United States'),
  Currency('EUR', '€', 'Eurozone'),
  Currency('GBP', '£', 'United Kingdom'),
  Currency('INR', '₹', 'India'),
  Currency('JPY', '¥', 'Japan'),
  Currency('CNY', '¥', 'China'),
  Currency('AUD', '\$', 'Australia'),
  Currency('CAD', '\$', 'Canada'),
  Currency('CHF', 'Fr', 'Switzerland'),
  Currency('HKD', '\$', 'Hong Kong'),
  Currency('SGD', '\$', 'Singapore'),
  Currency('SEK', 'kr', 'Sweden'),
  Currency('KRW', '₩', 'South Korea'),
  Currency('NOK', 'kr', 'Norway'),
  Currency('NZD', '\$', 'New Zealand'),
  Currency('DKK', 'kr', 'Denmark'),
  Currency('AED', 'د.إ', 'United Arab Emirates'),
  Currency('AFN', '؋', 'Afghanistan'),
  Currency('ALL', 'L', 'Albania'),
  Currency('AMD', '֏', 'Armenia'),
  Currency('ANG', 'ƒ', 'Netherlands Antilles'),
  Currency('AOA', 'Kz', 'Angola'),
  Currency('ARS', '\$', 'Argentina'),
  Currency('AWG', 'ƒ', 'Aruba'),
  Currency('AZN', '₼', 'Azerbaijan'),
  Currency('BAM', 'KM', 'Bosnia and Herzegovina'),
  Currency('BBD', '\$', 'Barbados'),
  Currency('BDT', '৳', 'Bangladesh'),
  Currency('BGN', 'лв', 'Bulgaria'),
  Currency('BHD', '.د.ب', 'Bahrain'),
  Currency('BIF', 'FBu', 'Burundi'),
  Currency('BMD', '\$', 'Bermuda'),
  Currency('BND', '\$', 'Brunei'),
  Currency('BOB', 'Bs.', 'Bolivia'),
  Currency('BRL', 'R\$', 'Brazil'),
  Currency('BSD', '\$', 'Bahamas'),
  Currency('BTN', 'Nu.', 'Bhutan'),
  Currency('BWP', 'P', 'Botswana'),
  Currency('BYN', 'Br', 'Belarus'),
  Currency('BZD', '\$', 'Belize'),
  Currency('CLP', '\$', 'Chile'),
  Currency('COP', '\$', 'Colombia'),
  Currency('CRC', '₡', 'Costa Rica'),
  Currency('CUP', '\$', 'Cuba'),
  Currency('CVE', '\$', 'Cape Verde'),
  Currency('CZK', 'Kč', 'Czech Republic'),
  Currency('DJF', 'Fdj', 'Djibouti'),
  Currency('DOP', '\$', 'Dominican Republic'),
  Currency('DZD', 'د.ج', 'Algeria'),
  Currency('EGP', 'E£', 'Egypt'),
  Currency('ERN', 'Nfk', 'Eritrea'),
  Currency('ETB', 'Br', 'Ethiopia'),
  Currency('FJD', '\$', 'Fiji'),
  Currency('FKP', '£', 'Falkland Islands'),
  Currency('GEL', '₾', 'Georgia'),
  Currency('GHS', '₵', 'Ghana'),
  Currency('GIP', '£', 'Gibraltar'),
  Currency('GMD', 'D', 'Gambia'),
  Currency('GNF', 'FG', 'Guinea'),
  Currency('GTQ', 'Q', 'Guatemala'),
  Currency('GYD', '\$', 'Guyana'),
  Currency('HNL', 'L', 'Honduras'),
  Currency('HUF', 'Ft', 'Hungary'),
  Currency('IDR', 'Rp', 'Indonesia'),
  Currency('ILS', '₪', 'Israel'),
  Currency('IQD', 'ع.د', 'Iraq'),
  Currency('ISK', 'kr', 'Iceland'),
  Currency('JMD', '\$', 'Jamaica'),
  Currency('JOD', 'د.ا', 'Jordan'),
  Currency('KES', 'KSh', 'Kenya'),
  Currency('KGS', 'с', 'Kyrgyzstan'),
  Currency('KHR', '៛', 'Cambodia'),
  Currency('KMF', 'CF', 'Comoros'),
  Currency('KWD', 'د.ك', 'Kuwait'),
  Currency('KYD', '\$', 'Cayman Islands'),
  Currency('KZT', '₸', 'Kazakhstan'),
  Currency('LAK', '₭', 'Laos'),
  Currency('LBP', '£', 'Lebanon'),
  Currency('LKR', 'Rs', 'Sri Lanka'),
  Currency('LRD', '\$', 'Liberia'),
  Currency('LSL', 'L', 'Lesotho'),
  Currency('LYD', 'ل.د', 'Libya'),
  Currency('MAD', 'د.م.', 'Morocco'),
  Currency('MDL', 'L', 'Moldova'),
  Currency('MGA', 'Ar', 'Madagascar'),
  Currency('MKD', 'ден', 'North Macedonia'),
  Currency('MMK', 'K', 'Myanmar'),
  Currency('MNT', '₮', 'Mongolia'),
  Currency('MOP', 'P', 'Macau'),
  Currency('MRU', 'UM', 'Mauritania'),
  Currency('MUR', '₨', 'Mauritius'),
  Currency('MVR', 'Rf', 'Maldives'),
  Currency('MWK', 'MK', 'Malawi'),
  Currency('MXN', '\$', 'Mexico'),
  Currency('MYR', 'RM', 'Malaysia'),
  Currency('MZN', 'MT', 'Mozambique'),
  Currency('NAD', '\$', 'Namibia'),
  Currency('NGN', '₦', 'Nigeria'),
  Currency('NIO', 'C\$', 'Nicaragua'),
  Currency('NPR', '₨', 'Nepal'),
  Currency('OMR', 'ر.ع.', 'Oman'),
  Currency('PAB', 'B/.', 'Panama'),
  Currency('PEN', 'S/.', 'Peru'),
  Currency('PGK', 'K', 'Papua New Guinea'),
  Currency('PHP', '₱', 'Philippines'),
  Currency('PKR', '₨', 'Pakistan'),
  Currency('PLN', 'zł', 'Poland'),
  Currency('PYG', 'Gs', 'Paraguay'),
  Currency('QAR', 'ر.ق', 'Qatar'),
  Currency('RON', 'lei', 'Romania'),
  Currency('RSD', 'дин.', 'Serbia'),
  Currency('RUB', '₽', 'Russia'),
  Currency('RWF', 'FRw', 'Rwanda'),
  Currency('SAR', 'ر.س', 'Saudi Arabia'),
  Currency('SBD', '\$', 'Solomon Islands'),
  Currency('SCR', '₨', 'Seychelles'),
  Currency('SDG', 'ج.س.', 'Sudan'),
  Currency('SHP', '£', 'Saint Helena'),
  Currency('SLL', 'Le', 'Sierra Leone'),
  Currency('SOS', 'S', 'Somalia'),
  Currency('SRD', '\$', 'Suriname'),
  Currency('SSP', '£', 'South Sudan'),
  Currency('STN', 'Db', 'São Tomé and Príncipe'),
  Currency('SVC', '\$', 'El Salvador'),
  Currency('SYP', '£', 'Syria'),
  Currency('SZL', 'L', 'Eswatini'),
  Currency('THB', '฿', 'Thailand'),
  Currency('TJS', 'SM', 'Tajikistan'),
  Currency('TMT', 'm', 'Turkmenistan'),
  Currency('TND', 'د.ت', 'Tunisia'),
  Currency('TOP', 'T\$', 'Tonga'),
  Currency('TRY', '₺', 'Turkey'),
  Currency('TTD', '\$', 'Trinidad and Tobago'),
  Currency('TWD', 'NT\$', 'Taiwan'),
  Currency('TZS', 'TSh', 'Tanzania'),
  Currency('UAH', '₴', 'Ukraine'),
  Currency('UGX', 'USh', 'Uganda'),
  Currency('UYU', '\$U', 'Uruguay'),
  Currency('UZS', 'сўм', 'Uzbekistan'),
  Currency('VES', 'Bs.S', 'Venezuela'),
  Currency('VND', '₫', 'Vietnam'),
  Currency('VUV', 'VT', 'Vanuatu'),
  Currency('WST', 'WS\$', 'Samoa'),
  Currency('XAF', 'FCFA', 'Central Africa (CEMAC)'),
  Currency('XCD', '\$', 'East Caribbean'),
  Currency('XOF', 'CFA', 'West Africa (UEMOA)'),
  Currency('XPF', '₣', 'French Pacific'),
  Currency('YER', '﷼', 'Yemen'),
  Currency('ZAR', 'R', 'South Africa'),
  Currency('ZMW', 'ZK', 'Zambia'),
];

/// Best-effort currency inferred from the device's regional locale settings.
/// This is a display default only; users can choose another currency in-app.
Currency deviceDefaultCurrency([Locale? locale]) {
  const fallback = Currency('USD', '\$', 'United States');
  try {
    final localeName = (locale ?? PlatformDispatcher.instance.locale)
        .toString();
    final currencyCode = NumberFormat.simpleCurrency(
      locale: localeName,
    ).currencyName;
    return supportedCurrencies.firstWhere(
      (currency) => currency.code == currencyCode,
      orElse: () => fallback,
    );
  } catch (_) {
    return fallback;
  }
}

final currencyProvider = NotifierProvider<CurrencyNotifier, Currency>(
  CurrencyNotifier.new,
);

class CurrencyNotifier extends Notifier<Currency> {
  static const _storageKey = 'preferred_currency_code';

  @override
  Currency build() {
    return _loadCurrency();
  }

  Currency _loadCurrency() {
    try {
      final box = HiveService.settingsBox;
      final savedCode = box.get(_storageKey);
      if (savedCode == null) return deviceDefaultCurrency();
      return supportedCurrencies.firstWhere(
        (c) => c.code == savedCode,
        orElse: deviceDefaultCurrency,
      );
    } catch (e) {
      return deviceDefaultCurrency();
    }
  }

  Future<void> setCurrency(Currency currency) async {
    state = currency;
    final box = HiveService.settingsBox;
    await box.put(_storageKey, currency.code);
  }
}
