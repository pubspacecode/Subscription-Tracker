import '../data/service_model.dart';
import '../data/subscription_model.dart';
import 'merchant_normalizer.dart';
import 'photo_text.dart';
import 'statement_formats.dart';
import 'statement_models.dart';
import 'statement_parser_service.dart';

/// What a photo or scan turned out to contain.
enum PhotoImportKind {
  /// A statement page with repeating payments.
  statement,

  /// A statement page whose transactions do not repeat.
  statementWithoutMatches,

  /// A screenshot listing several subscriptions (App Store, Google Play,
  /// bank standing orders).
  subscriptionList,

  /// One subscription: a receipt, invoice, email or plan screen.
  single,

  /// No usable text.
  nothing,
}

/// Details of one subscription read from a receipt or screenshot.
class PhotoSubscriptionDetails {
  const PhotoSubscriptionDetails({
    this.name,
    this.amount,
    this.currencyCode,
    this.cycle,
    this.nextRenewal,
    this.isFreeTrial = false,
    this.service,
  });

  final String? name;
  final double? amount;
  final String? currencyCode;
  final ({BillingCycle cycle, int multiplier})? cycle;
  final DateTime? nextRenewal;
  final bool isFreeTrial;
  final ServiceModel? service;

  bool get isEmpty => name == null && amount == null && nextRenewal == null;
}

class PhotoImportResult {
  const PhotoImportResult({
    required this.kind,
    this.subscriptions = const [],
    this.details = const PhotoSubscriptionDetails(),
    this.transactionsRead = 0,
    this.currencyMarkers = const [],
  });

  final PhotoImportKind kind;
  final List<DetectedSubscription> subscriptions;
  final PhotoSubscriptionDetails details;
  final int transactionsRead;
  final List<String?> currencyMarkers;
}

/// Reads subscriptions from photos and scans: statement pages, lists of
/// subscriptions and single receipts or plan screens, in many languages.
class PhotoImportAnalyzer {
  PhotoImportAnalyzer({
    required StatementParserService statementParser,
    required List<ServiceModel> services,
    required this.preferredCurrency,
    required this.supportedCurrencies,
    DateTime? today,
  }) : _statements = statementParser,
       _normalizer = MerchantNormalizer(services),
       _today = today ?? DateTime.now();

  final StatementParserService _statements;
  final MerchantNormalizer _normalizer;
  final String preferredCurrency;
  final Set<String> supportedCurrencies;
  final DateTime _today;

  static RegExp _words(String pattern) =>
      RegExp(pattern, caseSensitive: false, unicode: true);

  static final _totalWords = _words(
    r'(?<!sub[\s-]?)\btotal\b|grand total|amount due|amount paid|you paid|'
    r'charged|order total|gesamt|endbetrag|montant total|importe total|'
    r'totale|totaal|итого|合計|합계|合计|总计|कुल|الإجمالي',
  );
  static final _priceWords = _words(
    r'amount|price|paid|payment|plan|subscription|billed|bill|renews? at|'
    r'will be charged|cost|fee|monto|importe|precio|cargo|betrag|preis|'
    r'summe|montant|prix|importo|prezzo|valor|preço|bedrag|prijs|belopp|'
    r'pris|summa|beløp|kwota|cena|razem|tutar|fiyat|toplam|jumlah|harga|'
    r'сумма|цена|金額|料金|価格|금액|가격|金额|价格|المبلغ|السعر|राशि',
  );
  static final _negativeWords = _words(
    r'\btax\b|\bvat\b|\bgst\b|igst|cgst|sgst|\bhst\b|\bpst\b|mwst|ust\.|'
    r'\biva\b|\btva\b|discount|savings|you save|saved|subtotal|sub-total|'
    r'balance|refund|\btip\b|\bwas\b|previously|regular price|original price|'
    r'steuer|rabatt|remise|descuento|sconto|desconto|korting|скидка|налог|'
    r'消費税|税|割引|할인|세금|折扣|税额|ضريبة|خصم',
  );
  static final _trialWords = _words(
    r'free trial|trial ends|trial period|\btrial\b|probezeit|kostenlos testen|'
    r'essai gratuit|prueba gratuita|prova gratuita|teste grátis|'
    r'proefperiode|provperiod|okres próbny|ücretsiz deneme|uji coba gratis|'
    r'пробный период|無料トライアル|無料体験|무료 체험|免费试用|تجربة مجانية',
  );
  static final _renewWords = _words(
    r'renew|renewal|next billing|next bill|next payment|next charge|'
    r'billing date|due date|due on|\bdue\b|expires|expiry|expiration|'
    r'valid until|valid thru|ends on|trial ends|auto-renew|verlänger|'
    r'nächste zahlung|fällig|gültig bis|renouvel|prochain paiement|'
    r'prochaine facturation|expire|renov|próximo pago|próximo cobro|vence|'
    r'rinnov|prossimo pagamento|scadenza|scade|próximo pagamento|vernieuw|'
    r'volgende betaling|verloopt|förnyas|nästa betalning|fornyes|'
    r'neste betaling|odnowienie|następna płatność|yenilen|sonraki ödeme|'
    r'diperbarui|pembayaran berikutnya|продлен|следующ|действует до|'
    r'更新|次回|有効期限|갱신|다음 결제|만료|续订|续费|下次扣款|到期|تجديد|नवीनीकरण',
  );
  static final _paidWords = _words(
    r'paid on|charged on|purchase date|order date|invoice date|'
    r'date of purchase|transaction date|billed on|receipt date|\bdate\b|'
    r'datum|fecha|bezahlt|payé|pagado|pagato|betaald|betald|zapłacono|'
    r'ödendi|dibayar|оплачено|購入日|請求日|결제일|구매일|支付日期|购买日期|تاريخ',
  );
  static final _labelValue = _words(
    r'^(?:merchant|service|product|plan|item|app|subscription|description|'
    r'händler|produkt|commerçant|produit|comercio|producto|servizio|'
    r'prodotto|serviço|produto|サービス|상품|商品|产品)\s*[:：\-]\s*(.{2,60})$',
  );
  static final _notAName = _words(
    r'^(?:receipt|invoice|order|orders|subscriptions?|payments?|confirmation|'
    r'thank you|thanks|account|settings|cancel|manage|edit|done|back|'
    r'total|amount|date|details|summary|your|hello|hi)\b|^\d{1,2}:\d{2}|'
    r'^[\d\s.,:/\-%]+$',
  );

  /// Period phrases, most specific first.
  static final List<(RegExp, BillingCycle, int)> _periods = [
    (
      _words(
        r'every 2 weeks|bi-?weekly|fortnight|alle 2 wochen|toutes les 2 semaines|cada 2 semanas',
      ),
      BillingCycle.weekly,
      2,
    ),
    (
      _words(
        r'quarterly|every 3 months|/\s?3\s?mo|per quarter|vierteljährlich|'
        r'trimestriel|trimestral|trimestrale|kwartaal|kvartal|kwartaln|'
        r'3ヶ月|3か月|분기|季度|ежеквартальн',
      ),
      BillingCycle.monthly,
      3,
    ),
    (
      _words(
        r'every 6 months|semi-?annual|half-?yearly|halbjährlich|semestriel|'
        r'semestral|semestrale|半年|반기|6ヶ月|6か月',
      ),
      BillingCycle.monthly,
      6,
    ),
    (
      _words(
        r'/\s?wk\b|/\s?week|per week|a week|weekly|each week|wöchentlich|'
        r'hebdomadaire|semanal|settimanale|wekelijks|veckovis|tygodniow|'
        r'haftalık|mingguan|еженедельн|в неделю|毎週|週額|매주|주간|每周',
      ),
      BillingCycle.weekly,
      1,
    ),
    (
      _words(
        r'/\s?yr\b|/\s?year|per year|a year|yearly|annual|annually|each year|'
        r'jährlich|/\s?jahr|pro jahr|annuel|par an\b|/\s?an\b|anual|al año|'
        r'/\s?año|annuale|all.anno|/\s?anno|por ano|/\s?ano\b|jaarlijks|'
        r'per jaar|årlig|per år|/\s?år|vuosi|roczn|yıllık|tahunan|per tahun|'
        r'ежегодн|в год|/\s?год|年額|毎年|/\s?年|年払い|매년|연간|/\s?년|每年|包年|'
        r'سنوي|वार्षिक|प्रति वर्ष',
      ),
      BillingCycle.yearly,
      1,
    ),
    (
      _words(
        r'/\s?mo\b|/\s?month|/\s?mth|per month|a month|monthly|each month|'
        r'month-to-month|monatlich|/\s?monat|pro monat|mensuel|par mois|'
        r'/\s?mois|mensual|al mes|/\s?mes\b|mensile|al mese|mensal|por mês|'
        r'/\s?mês|maandelijks|per maand|månadsvis|per månad|/\s?mån|månedlig|'
        r'kuukausi|miesięcz|aylık|bulanan|per bulan|/\s?bulan|ежемесячн|'
        r'в месяц|/\s?мес|月額|毎月|/\s?月|月払い|매월|월간|/\s?월|每月|包月|'
        r'شهري|मासिक|प्रति माह',
      ),
      BillingCycle.monthly,
      1,
    ),
  ];

  PhotoImportResult analyze(List<OcrPage> pages) {
    final rows = [for (final page in pages) ...PhotoRows.build(page.lines)];
    if (rows.isEmpty && pages.every((page) => page.tables.isEmpty)) {
      return const PhotoImportResult(kind: PhotoImportKind.nothing);
    }
    final text = rows.map((row) => row.text).join('\n');
    final markers = StatementCurrency.markersIn(text);

    // 1. A statement page: several dated transactions.
    final transactions = <Transaction>[
      ..._statements.parseText(text),
      for (final page in pages)
        for (final table in page.tables)
          ..._statements.parseSpreadsheetRows(table),
    ];
    final unique = {
      for (final transaction in transactions)
        '${transaction.date}|${transaction.description}|${transaction.amount}':
            transaction,
    }.values.toList();
    if (unique.length >= 3) {
      final found = _statements.analyzeRecurrence(unique);
      return PhotoImportResult(
        kind: found.isEmpty
            ? PhotoImportKind.statementWithoutMatches
            : PhotoImportKind.statement,
        subscriptions: found,
        transactionsRead: unique.length,
        currencyMarkers: markers,
      );
    }

    // 2. A list of subscriptions, such as the App Store or Google Play
    // subscriptions page.
    final list = _subscriptionList(rows);
    if (list.length >= 2) {
      return PhotoImportResult(
        kind: PhotoImportKind.subscriptionList,
        subscriptions: list,
        currencyMarkers: markers,
      );
    }

    // 3. One subscription.
    final details = singleDetails(rows);
    return PhotoImportResult(
      kind: details.isEmpty ? PhotoImportKind.nothing : PhotoImportKind.single,
      details: details,
      currencyMarkers: markers,
    );
  }

  /// Fields of a single receipt, invoice, email or plan screen.
  PhotoSubscriptionDetails singleDetails(List<PhotoRow> rows) {
    final text = rows.map((row) => row.text).join('\n');
    final style = NumberStyle.infer(text);

    // Amount: the value most clearly presented as the price.
    ({AmountToken token, int row, int score})? best;
    for (var index = 0; index < rows.length; index++) {
      final row = rows[index].text;
      final masked = _withoutDates(row);
      for (final token in AmountScanner.scan(masked, style)) {
        if (!token.isStrong(style) || token.value <= 0) continue;
        if (token.value >= 100000000) continue;
        final looksLikeYear =
            !token.hasFraction &&
            !token.hasCurrency &&
            token.value >= 1900 &&
            token.value <= 2100;
        if (looksLikeYear) continue;
        var score = 0;
        if (token.hasCurrency) score += 2;
        if (token.hasFraction) score += 1;
        if (_totalWords.hasMatch(row)) score += 4;
        if (_priceWords.hasMatch(row)) score += 2;
        if (_period(row) != null) score += 3;
        if (index + 1 < rows.length && _period(rows[index + 1].text) != null) {
          score += 2;
        }
        if (index > 0 &&
            (_totalWords.hasMatch(rows[index - 1].text) ||
                _priceWords.hasMatch(rows[index - 1].text)) &&
            masked.replaceRange(token.start, token.end, '').trim().length < 4) {
          score += 2;
        }
        if (_negativeWords.hasMatch(row)) score -= 5;
        if (best == null || score > best.score) {
          best = (token: token, row: index, score: score);
        }
      }
    }

    // Billing period: beside the price first, then anywhere.
    ({BillingCycle cycle, int multiplier})? cycle;
    if (best != null) {
      cycle =
          _period(rows[best.row].text) ??
          (best.row + 1 < rows.length ? _period(rows[best.row + 1].text) : null);
    }
    cycle ??= _period(text);

    final trial = _trialWords.hasMatch(text);
    final nextRenewal = _renewalDate(rows, cycle);
    final name = _name(rows);
    final currency = StatementCurrency.detect(
      [
        if (best?.token.currencyText != null) ...List.filled(3, best!.token.currencyText),
        ...StatementCurrency.markersIn(text),
      ],
      preferredCode: preferredCurrency,
      supportedCodes: supportedCurrencies,
    );

    return PhotoSubscriptionDetails(
      name: name?.displayName,
      service: name?.service,
      amount: best?.token.value,
      currencyCode: currency,
      cycle: cycle,
      nextRenewal: nextRenewal,
      isFreeTrial: trial,
    );
  }

  static ({BillingCycle cycle, int multiplier})? _period(String text) {
    for (final (pattern, cycle, multiplier) in _periods) {
      if (pattern.hasMatch(text)) {
        return (cycle: cycle, multiplier: multiplier);
      }
    }
    return null;
  }

  static String _withoutDates(String row) {
    var masked = row;
    for (final hit in StatementDates.findAll(row).reversed) {
      masked = masked.replaceRange(
        hit.start,
        hit.end,
        ' ' * (hit.end - hit.start),
      );
    }
    return masked;
  }

  /// The service name: a known service, a labelled value ("Plan: ..."), or
  /// the most prominent text near the top.
  ({String displayName, ServiceModel? service})? _name(List<PhotoRow> rows) {
    MerchantIdentity? store;
    for (final row in rows) {
      for (final part in row.text.split(RegExp(r'\s{2,}'))) {
        final identity = _normalizer.identify(part);
        if (!identity.isKnownBrand) continue;
        if (identity.isStoreLike) {
          store ??= identity;
          continue;
        }
        return (displayName: identity.displayName, service: identity.service);
      }
    }
    for (final row in rows) {
      final match = _labelValue.firstMatch(row.text.trim());
      if (match != null) {
        return (displayName: match.group(1)!.trim(), service: null);
      }
    }
    if (store != null) {
      return (displayName: store.displayName, service: store.service);
    }
    if (rows.isEmpty) return null;
    final pageBottom = rows.map((row) => row.top).reduce((a, b) => a > b ? a : b);
    final candidates = rows.where((row) {
      final value = row.text.trim();
      return row.top <= pageBottom * 0.5 &&
          value.length <= 40 &&
          RegExp(r'\p{L}{3,}', unicode: true).hasMatch(value) &&
          !_notAName.hasMatch(value) &&
          AmountScanner.scan(value, const NumberStyle()).isEmpty &&
          !StatementDates.containsDate(value);
    }).toList();
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => b.height.compareTo(a.height));
    return (displayName: candidates.first.text.trim(), service: null);
  }

  /// The next renewal: a date labelled as a renewal or due date, or the
  /// next cycle after a payment date. Always today or later.
  DateTime? _renewalDate(
    List<PhotoRow> rows,
    ({BillingCycle cycle, int multiplier})? cycle,
  ) {
    ({DateTime date, int score, bool renewal})? best;
    final order = _dateOrder(rows);
    for (var index = 0; index < rows.length; index++) {
      final row = rows[index].text;
      final previous = index > 0 ? rows[index - 1].text : '';
      final renewal = _renewWords.hasMatch(row) || _renewWords.hasMatch(previous);
      final paid = _paidWords.hasMatch(row) || _paidWords.hasMatch(previous);
      final dates = <DateTime>[
        for (final hit in StatementDates.findAll(row))
          if (hit.resolve(order) case final date?) date,
        ..._yearlessDates(row, future: renewal),
      ];
      for (final date in dates) {
        var score = 0;
        if (_renewWords.hasMatch(row)) score += 5;
        if (_renewWords.hasMatch(previous)) score += 3;
        if (_trialWords.hasMatch(row)) score += 2;
        if (paid) score += 1;
        if (best == null || score > best.score) {
          best = (date: date, score: score, renewal: renewal);
        }
      }
    }
    if (best == null) return null;
    var date = best.date;
    final step = cycle ?? (cycle: BillingCycle.monthly, multiplier: 1);
    if (!best.renewal) date = _advance(date, step);
    final today = DateTime(_today.year, _today.month, _today.day);
    var guard = 0;
    while (date.isBefore(today) && guard++ < 500) {
      date = _advance(date, step);
    }
    return date;
  }

  DateOrder _dateOrder(List<PhotoRow> rows) {
    for (final row in rows) {
      for (final hit in StatementDates.findAll(row.text)) {
        if (hit.first == null) continue;
        if (hit.first! > 12) return DateOrder.dayFirst;
        if (hit.second! > 12) return DateOrder.monthFirst;
      }
    }
    const monthFirstCurrencies = {'USD', 'PHP', 'CAD'};
    return monthFirstCurrencies.contains(preferredCurrency)
        ? DateOrder.monthFirst
        : DateOrder.dayFirst;
  }

  /// "Renews 14 March" or "March 14" without a year, as shown on store
  /// subscription pages: the next such day for renewals, the last otherwise.
  List<DateTime> _yearlessDates(String row, {required bool future}) {
    if (StatementDates.findAll(row).isNotEmpty) return const [];
    final results = <DateTime>[];
    final patterns = [
      RegExp(r'(?<![\d])(\d{1,2})\.?\s+(\p{L}{3,})\.?(?![\p{L}])', unicode: true),
      RegExp(r'(?<![\p{L}])(\p{L}{3,})\.?\s+(\d{1,2})(?![\d])', unicode: true),
    ];
    for (var index = 0; index < patterns.length; index++) {
      for (final match in patterns[index].allMatches(row)) {
        final day = int.parse(match.group(index == 0 ? 1 : 2)!);
        final month = StatementDates.monthNumber(
          match.group(index == 0 ? 2 : 1)!,
        );
        if (month == null || day < 1 || day > 31) continue;
        var date = DateTime(_today.year, month, day);
        if (date.month != month) continue;
        final today = DateTime(_today.year, _today.month, _today.day);
        if (future && date.isBefore(today)) {
          date = DateTime(_today.year + 1, month, day);
        } else if (!future && date.isAfter(today)) {
          date = DateTime(_today.year - 1, month, day);
        }
        results.add(date);
      }
    }
    return results;
  }

  /// Entries of a subscriptions page: a known service followed within a few
  /// rows by its renewal date or price.
  List<DetectedSubscription> _subscriptionList(List<PhotoRow> rows) {
    final anchors = <({int row, MerchantIdentity identity})>[];
    for (var index = 0; index < rows.length; index++) {
      final identity = _normalizer.identify(rows[index].text);
      if (identity.isKnownBrand && !identity.isStoreLike) {
        if (anchors.isNotEmpty &&
            anchors.last.identity.groupKey == identity.groupKey &&
            index - anchors.last.row <= 1) {
          continue;
        }
        anchors.add((row: index, identity: identity));
      }
    }
    if (anchors.length < 2) return const [];

    final entries = <DetectedSubscription>[];
    for (var anchorIndex = 0; anchorIndex < anchors.length; anchorIndex++) {
      final anchor = anchors[anchorIndex];
      final end = anchorIndex + 1 < anchors.length
          ? anchors[anchorIndex + 1].row
          : (anchor.row + 4).clamp(0, rows.length);
      final block = rows.sublist(anchor.row, end.clamp(anchor.row + 1, rows.length));
      if (!block.any((row) => _renewWords.hasMatch(row.text)) &&
          !block.any(
            (row) => AmountScanner.scan(
              _withoutDates(row.text),
              NumberStyle.infer(row.text),
            ).any((token) => token.hasCurrency),
          )) {
        continue;
      }
      final details = singleDetails(block);
      final cycle =
          details.cycle ?? (cycle: BillingCycle.monthly, multiplier: 1);
      final next = details.nextRenewal;
      if (next == null && details.amount == null) continue;
      final nextDate = next ?? _advance(_today, cycle);
      entries.add(
        DetectedSubscription(
          name: anchor.identity.displayName,
          amount: details.amount ?? 0,
          billingCycle: cycle.cycle,
          recurrenceFrequency: cycle.multiplier,
          nextDate: nextDate,
          lastPaymentDate: _advance(nextDate, cycle, backwards: true),
          frequencyCount: 1,
          confidence: 0.9,
          iconCodePoint: anchor.identity.service?.iconCodePoint,
          colorValue: anchor.identity.service?.colorValue,
        ),
      );
    }
    return entries;
  }

  static DateTime _advance(
    DateTime date,
    ({BillingCycle cycle, int multiplier}) step, {
    bool backwards = false,
  }) {
    final direction = backwards ? -1 : 1;
    if (step.cycle == BillingCycle.weekly) {
      return date.add(Duration(days: 7 * step.multiplier * direction));
    }
    final months =
        (step.cycle == BillingCycle.yearly ? 12 : step.multiplier) * direction;
    final first = DateTime(date.year, date.month + months, 1);
    final lastDay = DateTime(first.year, first.month + 1, 0).day;
    return DateTime(
      first.year,
      first.month,
      date.day > lastDay ? lastDay : date.day,
    );
  }
}
