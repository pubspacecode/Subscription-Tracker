import '../data/service_model.dart';

/// Who a statement line was paid to, after removing payment-processor
/// prefixes, references and location noise.
class MerchantIdentity {
  const MerchantIdentity({
    required this.groupKey,
    required this.displayName,
    this.service,
    this.isKnownBrand = false,
    this.isStoreLike = false,
  });

  /// A brand that also sells one-off items, such as an app store.
  final bool isStoreLike;

  /// Lines with the same key are treated as the same merchant.
  final String groupKey;
  final String displayName;
  final ServiceModel? service;

  /// Matched the service catalog or a built-in brand alias.
  final bool isKnownBrand;
}

class MerchantNormalizer {
  MerchantNormalizer(List<ServiceModel> services)
    : _services = [
        for (final service in services)
          for (final name in {service.name, ...service.keywords})
            if (_compact(name).length >= 3)
              (service: service, compact: _compact(name)),
      ]..sort((a, b) => b.compact.length.compareTo(a.compact.length));

  final List<({ServiceModel service, String compact})> _services;

  /// Spellings that bank descriptors use for global services, including
  /// local scripts. The key is the display name (and catalog name when the
  /// catalog has it).
  static const Map<String, List<String>> brandAliases = {
    'Netflix': ['netflix', 'ネットフリックス', '넷플릭스', '网飞', 'нетфликс'],
    'YouTube Premium': [
      'youtube premium',
      'youtubepremium',
      'youtube prem',
      'google youtube',
      'ユーチューブ',
      '유튜브',
    ],
    'YouTube Music': ['youtube music', 'youtubemusic'],
    'Amazon Prime Video': [
      'prime video',
      'primevideo',
      'amazon prime',
      'amzn prime',
      'prime member',
      'amazonprime',
      'アマゾンプライム',
      'プライム会費',
      '아마존 프라임',
    ],
    'Disney+': ['disney plus', 'disneyplus', 'disney+', 'ディズニープラス', '디즈니플러스'],
    'Hulu': ['hulu'],
    'Max': ['hbo max', 'hbomax', 'max.com'],
    'Apple Services': ['apple.com/bill', 'apple com bill', 'itunes', 'app store'],
    'Spotify': ['spotify', 'スポティファイ', '스포티파이'],
    'Google One': ['google one', 'googleone', 'google storage'],
    'ChatGPT Plus': ['openai', 'chatgpt'],
    'Anthropic Claude': ['anthropic', 'claude.ai'],
    'Microsoft 365': [
      'microsoft 365',
      'microsoft*365',
      'msft 365',
      'office 365',
      'ms 365',
      'microsoft office',
    ],
    'Adobe Creative Cloud': ['adobe'],
    'Xbox Game Pass Ultimate': ['xbox', 'game pass', 'gamepass'],
    'PlayStation Plus': ['playstation', 'sony interactive', 'psn'],
    'Nintendo Switch Online': ['nintendo'],
    'Audible': ['audible'],
    'Paramount+': ['paramount'],
    'Crunchyroll': ['crunchyroll'],
    'Yandex Plus': ['yandex plus', 'яндекс плюс', 'яндекс.плюс', 'yandex.plus'],
    'Kinopoisk': ['kinopoisk', 'кинопоиск'],
    'JioHotstar': ['hotstar', 'jiohotstar', 'jio hotstar'],
    'iQIYI': ['iqiyi', '爱奇艺'],
    'Tencent Video': ['腾讯视频', 'tencent video'],
    'Bilibili': ['bilibili', '哔哩哔哩'],
    'U-NEXT': ['u-next', 'unext'],
    'Coupang Wow': ['coupang', '쿠팡'],
    'Naver Plus': ['naver plus', '네이버플러스', '네이버 플러스'],
    'Canal+': ['canal+', 'canal plus', 'canalplus'],
    'DAZN': ['dazn'],
  };

  /// Brands whose charges are often one-off purchases (apps, games, shop
  /// orders). A single charge from them is not suggested on its own.
  static const Set<String> storeLikeBrands = {
    'Apple Services',
    'Xbox Game Pass Ultimate',
    'PlayStation Plus',
    'Nintendo Switch Online',
    'Coupang Wow',
  };

  /// Processor or wallet names that appear before the real merchant.
  static const Set<String> _processors = {
    'paypal', 'pp', 'sq', 'sqr', 'tst', 'sp', 'stripe', 'google', 'goog',
    'apple', 'applepay', 'gpay', 'razorpay', 'rzp', 'payu', 'paytm',
    'phonepe', 'billdesk', 'ccavenue', 'cashfree', 'juspay', 'paddle', 'fs',
    'fastspring', 'ccbill', 'dlocal', 'dlo', 'ebanx', 'adyen', 'worldpay',
    'sumup', 'zettle', 'izettle', 'iz', 'klarna', 'mollie', 'wl', 'pypl',
  };

  /// Processors that never are the merchant themselves, even without a '*'.
  static const Set<String> _alwaysProcessors = {
    'paypal', 'pypl', 'pp', 'sq', 'sqr', 'tst', 'stripe', 'razorpay', 'rzp',
    'payu', 'paytm', 'phonepe', 'billdesk', 'ccavenue', 'cashfree', 'juspay',
    'paddle', 'fastspring', 'ccbill', 'dlocal', 'ebanx', 'adyen', 'worldpay',
    'sumup', 'zettle', 'izettle', 'klarna', 'mollie',
  };

  /// Payment-method, bank, legal-form and filler words in many languages.
  static const Set<String> _noise = {
    // Payment rails and methods.
    'payment', 'payments', 'pymt', 'pmt', 'pay', 'purchase', 'pos', 'ach',
    'nach', 'ecs', 'upi', 'imps', 'neft', 'rtgs', 'bil', 'billpay', 'debit',
    'credit', 'card', 'cards', 'visa', 'mastercard', 'maestro', 'rupay',
    'amex', 'transaction', 'txn', 'trx', 'online', 'intl', 'international',
    'internet', 'recurring', 'autopay', 'auto', 'bill', 'billing', 'mandate',
    'emi', 'direct', 'standing', 'order', 'contactless', 'ref', 'dr', 'cr',
    'p2m', 'p2a', 'mob', 'mobile', 'web', 'ecom', 'ecommerce',
    'subscription', 'subscr', 'subs', 'renewal', 'monthly', 'annual',
    'yearly', 'quarterly', 'fee', 'charge', 'charges',
    // European direct debit and card wording.
    'sepa', 'prlv', 'lastschrift', 'basislastschrift', 'folgelastschrift',
    'kartenzahlung', 'kartenzahlg', 'dauerauftrag', 'gutschrift',
    'überweisung', 'ueberweisung', 'domiciliacion', 'domiciliación',
    'recibo', 'adeudo', 'compra', 'pago', 'tarjeta', 'achat', 'carte', 'cb',
    'paiement', 'prelevement', 'prélèvement', 'vir', 'virement', 'addebito',
    'pagamento', 'acquisto', 'betaling', 'kortbetaling', 'korttransaktion',
    'kortköp', 'köp', 'autogiro', 'betalingsservice', 'avtalegiro',
    // Legal forms.
    'inc', 'ltd', 'llc', 'plc', 'gmbh', 'ag', 'bv', 'nv', 'sa', 'sas',
    'sarl', 'srl', 'spa', 'ab', 'as', 'asa', 'oy', 'oyj', 'aps', 'pty',
    'pvt', 'private', 'limited', 'corp', 'corporation', 'co', 'company', 'kk',
    // Filler.
    'the', 'via', 'and', 'of', 'www', 'com', 'net', 'org', 'http', 'https',
  };

  static String _compact(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}+]', unicode: true), '');

  MerchantIdentity identify(String description) {
    final lower = description.toLowerCase();
    final rawCompact = _compact(lower);
    final tokens = cleanTokens(description);
    final cleanedCompact = tokens.join();

    // 1. Brand aliases, longest spelling first.
    String? brand;
    var brandLength = 0;
    for (final entry in brandAliases.entries) {
      for (final alias in entry.value) {
        final aliasCompact = _compact(alias);
        if (aliasCompact.length < 3 || aliasCompact.length <= brandLength) {
          continue;
        }
        final matches = aliasCompact.length >= 4
            ? rawCompact.contains(aliasCompact)
            : tokens.isNotEmpty && tokens.first == aliasCompact;
        if (matches) {
          brand = entry.key;
          brandLength = aliasCompact.length;
        }
      }
    }

    // 2. The service catalog. Short names ("Max", "Box") must be the whole
    // merchant, not part of another word.
    ServiceModel? service;
    if (brand != null) {
      final brandCompact = _compact(brand);
      for (final candidate in _services) {
        if (candidate.compact == brandCompact) {
          service = candidate.service;
          break;
        }
      }
    }
    if (service == null && cleanedCompact.isNotEmpty) {
      for (final candidate in _services) {
        final name = candidate.compact;
        final matches = name.length >= 5
            ? cleanedCompact.contains(name) || rawCompact.contains(name)
            : cleanedCompact == name;
        if (matches) {
          service = candidate.service;
          break;
        }
      }
    }

    final storeLike = brand != null && storeLikeBrands.contains(brand);
    if (service != null) {
      return MerchantIdentity(
        groupKey: 'service:${service.id}',
        displayName: service.name,
        service: service,
        isKnownBrand: true,
        isStoreLike: storeLike,
      );
    }
    if (brand != null) {
      return MerchantIdentity(
        groupKey: 'brand:${_compact(brand)}',
        displayName: brand,
        isKnownBrand: true,
        isStoreLike: storeLike,
      );
    }
    if (tokens.isEmpty) {
      return MerchantIdentity(groupKey: '', displayName: description.trim());
    }
    // Reference suffixes glued to a name ("SPOTIFYAB", "SPOTIFYCD") would
    // split one merchant into many, so group on a stable prefix.
    final first = tokens.first;
    final key = first.length >= 6 ? first.substring(0, 6) : first;
    return MerchantIdentity(
      groupKey: 'merchant:$key',
      displayName: _titleCase(tokens.take(2).join(' ')),
    );
  }

  /// Significant lower-case words of a descriptor, in order.
  static List<String> cleanTokens(String description) {
    var text = description.toLowerCase();
    text = text.replaceAll(RegExp(r'\S*@\S*'), ' ');
    text = text.replaceAll(RegExp(r'https?://|www\.'), ' ');
    text = text.replaceAll(
      RegExp(
        r'\.(?:com|net|org|io|tv|co|app|ai|me|fm|de|fr|es|it|nl|se|no|dk|fi|jp|kr|in|au|uk|ca|us|eu)(?:\.[a-z]{2})?(?![\p{L}])',
        unicode: true,
      ),
      ' ',
    );
    if (text.contains('*')) {
      final star = text.indexOf('*');
      final left = _words(text.substring(0, star));
      final right = text.substring(star + 1);
      final leftIsProcessor =
          left.isEmpty || left.every(_processors.contains);
      text = leftIsProcessor ? right : text.substring(0, star);
    }
    final words = _words(text);
    final result = <String>[];
    for (final word in words) {
      if (word.contains(RegExp(r'\d'))) continue;
      if (_noise.contains(word)) continue;
      if (result.isEmpty && _alwaysProcessors.contains(word)) continue;
      // Two-letter Latin words are usually state or country codes.
      if (word.length <= 2 && RegExp(r'^[a-z]+$').hasMatch(word)) continue;
      result.add(word);
    }
    return result;
  }

  static List<String> _words(String text) => text
      .split(RegExp(r'[^\p{L}\p{N}+]+', unicode: true))
      .map((word) => word.replaceAll(RegExp(r'^\++|\++$'), ''))
      .where((word) => word.isNotEmpty)
      .toList();

  static String _titleCase(String value) => value
      .split(' ')
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');
}
