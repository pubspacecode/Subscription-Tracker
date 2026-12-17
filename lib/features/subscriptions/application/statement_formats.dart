import 'package:intl/date_symbol_data_local.dart' show dateTimeSymbolMap;

/// Whether ambiguous numeric dates such as 01/02/2026 are day-first
/// (1 February) or month-first (2 January).
enum DateOrder { dayFirst, monthFirst }

/// A date found in statement text, kept in its raw parts so the day/month
/// order can be decided once for the whole file rather than row by row.
class DateHit {
  const DateHit._({
    required this.start,
    required this.end,
    this.year,
    this.first,
    this.second,
    this.month,
    this.day,
  });

  final int start;
  final int end;

  /// Null when the date was printed without a year ("Jan 03", "03/01").
  final int? year;

  /// Numeric day/month parts whose order is not yet known.
  final int? first;
  final int? second;

  /// Set when the month is unambiguous (named month, year-first or CJK).
  final int? month;
  final int? day;

  bool get isAmbiguousNumeric =>
      first != null && first! <= 12 && second! <= 12 && first != second;

  /// Resolves the date. Two-digit years become 19xx/20xx and yearless dates
  /// use [yearFor].
  DateTime? resolve(DateOrder order, {int Function(int month, int day)? yearFor}) {
    int m;
    int d;
    if (month != null) {
      m = month!;
      d = day!;
    } else {
      final dayFirst = switch ((first! > 12, second! > 12)) {
        (true, false) => true,
        (false, true) => false,
        (true, true) => null,
        (false, false) => order == DateOrder.dayFirst,
      };
      if (dayFirst == null) return null;
      d = dayFirst ? first! : second!;
      m = dayFirst ? second! : first!;
    }
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    var y = year ?? yearFor?.call(m, d) ?? DateTime.now().year;
    if (y < 100) y += y >= 70 ? 1900 : 2000;
    final date = DateTime(y, m, d);
    // Reject 31 April and similar overflows.
    if (date.month != m || date.day != d) return null;
    return date;
  }
}

class StatementDates {
  StatementDates._();

  static final RegExp _yearFirst = RegExp(
    r'(?<![\d.,])(\d{4})([/.\-])\s?(\d{1,2})\2\s?(\d{1,2})\.?(?![\d])',
  );
  static final RegExp _yearLast = RegExp(
    r'(?<![\d.,])(\d{1,2})([/.\-])(\d{1,2})\2(\d{4}|\d{2})(?![\d]|[.,]\d)',
  );
  static final RegExp _cjk = RegExp(
    r'(\d{4})\s*[年년]\s*(\d{1,2})\s*[月월]\s*(\d{1,2})\s*[日일]?',
  );
  static final RegExp _dayNameYear = RegExp(
    r'(?<![\d\p{L}])(\d{1,2})(?:\.|º|er|st|nd|rd|th)?[\s\-/]+(?:de\s+)?(\p{L}{3,}\.?)[\s\-/,]+(?:de\s+)?(\d{4}|\d{2})(?![\d]|[.,]\d)',
    unicode: true,
  );
  static final RegExp _nameDayYear = RegExp(
    r'(?<![\p{L}])(\p{L}{3,}\.?)\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4}|\d{2})(?![\d]|[.,]\d)',
    unicode: true,
  );
  static final RegExp _yearlessNumeric = RegExp(r'^(\d{1,2})([/.\-])(\d{1,2})(?=\s)');
  static final RegExp _yearlessDayName = RegExp(
    r'^(\d{1,2})[\s\-]+(\p{L}{3,}\.?)(?=\s)',
    unicode: true,
  );
  static final RegExp _yearlessNameDay = RegExp(
    r'^(\p{L}{3,}\.?)\s+(\d{1,2})(?=\s)',
    unicode: true,
  );

  static Map<String, int>? _monthLookup;

  /// Month names and abbreviations in every locale bundled with intl,
  /// lower-cased, with and without a trailing period.
  static Map<String, int> get monthLookup {
    final cached = _monthLookup;
    if (cached != null) return cached;
    final lookup = <String, int>{};
    void add(String name, int month) {
      final lower = name.toLowerCase().trim();
      if (lower.isEmpty) return;
      for (final variant in {lower, lower.replaceAll('.', '')}) {
        if (variant.length >= 3) lookup.putIfAbsent(variant, () => month);
      }
    }

    final symbols = dateTimeSymbolMap();
    // English first so it wins any spelling that collides with another locale.
    final locales = ['en', ...symbols.keys.where((key) => key != 'en')];
    for (final locale in locales) {
      final data = symbols[locale];
      if (data == null) continue;
      for (final list in [
        data.MONTHS,
        data.SHORTMONTHS,
        data.STANDALONEMONTHS,
        data.STANDALONESHORTMONTHS,
      ]) {
        for (var index = 0; index < list.length && index < 12; index++) {
          add(list[index], index + 1);
        }
      }
    }
    // Common bank abbreviations not in CLDR.
    for (final entry in {'sept': 9, 'june': 6, 'july': 7}.entries) {
      lookup.putIfAbsent(entry.key, () => entry.value);
    }
    return _monthLookup = lookup;
  }

  static int? monthNumber(String token) =>
      monthLookup[token.toLowerCase().replaceAll('.', '')] ??
      monthLookup[token.toLowerCase()];

  /// Every full date (with a year) in [text], left to right, without overlaps.
  static List<DateHit> findAll(String text) {
    final hits = <DateHit>[];
    for (final match in _yearFirst.allMatches(text)) {
      hits.add(
        DateHit._(
          start: match.start,
          end: match.end,
          year: int.parse(match.group(1)!),
          month: int.parse(match.group(3)!),
          day: int.parse(match.group(4)!),
        ),
      );
    }
    for (final match in _cjk.allMatches(text)) {
      hits.add(
        DateHit._(
          start: match.start,
          end: match.end,
          year: int.parse(match.group(1)!),
          month: int.parse(match.group(2)!),
          day: int.parse(match.group(3)!),
        ),
      );
    }
    for (final match in _yearLast.allMatches(text)) {
      hits.add(
        DateHit._(
          start: match.start,
          end: match.end,
          year: int.parse(match.group(4)!),
          first: int.parse(match.group(1)!),
          second: int.parse(match.group(3)!),
        ),
      );
    }
    for (final match in _dayNameYear.allMatches(text)) {
      final month = monthNumber(match.group(2)!);
      if (month == null) continue;
      hits.add(
        DateHit._(
          start: match.start,
          end: match.end,
          year: int.parse(match.group(3)!),
          month: month,
          day: int.parse(match.group(1)!),
        ),
      );
    }
    for (final match in _nameDayYear.allMatches(text)) {
      final month = monthNumber(match.group(1)!);
      if (month == null) continue;
      hits.add(
        DateHit._(
          start: match.start,
          end: match.end,
          year: int.parse(match.group(3)!),
          month: month,
          day: int.parse(match.group(2)!),
        ),
      );
    }
    hits.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart != 0 ? byStart : b.end.compareTo(a.end);
    });
    final result = <DateHit>[];
    var lastEnd = -1;
    for (final hit in hits) {
      if (hit.start < lastEnd) continue;
      // Discard impossible values such as 45/13/2026.
      if (hit.resolve(DateOrder.dayFirst) == null &&
          hit.resolve(DateOrder.monthFirst) == null) {
        continue;
      }
      result.add(hit);
      lastEnd = hit.end;
    }
    return result;
  }

  static bool containsDate(String text) => findAll(text).isNotEmpty;

  /// A date printed without a year at the very start of a statement line.
  static DateHit? yearlessAtStart(String line) {
    final numeric = _yearlessNumeric.firstMatch(line);
    if (numeric != null) {
      final hit = DateHit._(
        start: 0,
        end: numeric.end,
        first: int.parse(numeric.group(1)!),
        second: int.parse(numeric.group(3)!),
      );
      if (hit.resolve(DateOrder.dayFirst, yearFor: (_, _) => 2000) != null ||
          hit.resolve(DateOrder.monthFirst, yearFor: (_, _) => 2000) != null) {
        return hit;
      }
    }
    final dayName = _yearlessDayName.firstMatch(line);
    if (dayName != null) {
      final month = monthNumber(dayName.group(2)!);
      if (month != null) {
        return DateHit._(
          start: 0,
          end: dayName.end,
          month: month,
          day: int.parse(dayName.group(1)!),
        );
      }
    }
    final nameDay = _yearlessNameDay.firstMatch(line);
    if (nameDay != null) {
      final month = monthNumber(nameDay.group(1)!);
      if (month != null) {
        return DateHit._(
          start: 0,
          end: nameDay.end,
          month: month,
          day: int.parse(nameDay.group(2)!),
        );
      }
    }
    return null;
  }

  /// Parses a value that should be a date by itself, such as a spreadsheet
  /// cell. Handles ISO timestamps and Excel serial day numbers.
  static DateHit? parseCell(String value) {
    final text = value.trim();
    if (text.isEmpty) return null;
    final serial = RegExp(r'^(\d{5})(?:\.0+)?$').firstMatch(text);
    if (serial != null) {
      final days = int.parse(serial.group(1)!);
      if (days >= 20000 && days <= 80000) {
        final date = DateTime(1899, 12, 30).add(Duration(days: days));
        return DateHit._(
          start: 0,
          end: text.length,
          year: date.year,
          month: date.month,
          day: date.day,
        );
      }
    }
    final hits = findAll(text);
    if (hits.isEmpty) return null;
    // Accept "2026-01-10T00:00:00.000" and "10/01/2026 09:14".
    return hits.first.start <= 1 ? hits.first : null;
  }
}

/// How amounts are written in one file: decimal separator and the number of
/// fraction digits (0 for yen/won, 3 for dinars).
class NumberStyle {
  const NumberStyle({this.decimalSeparator = '.', this.fractionDigits = 2});

  final String decimalSeparator;
  final int fractionDigits;

  static final RegExp _zeroDecimalMarker = RegExp(
    r'¥|円|₩|원|₫|\b(?:JPY|KRW|VND|IDR|CLP|ISK|UGX|PYG|HUF)\b|\bRp\.?\s?\d',
  );
  static final RegExp _threeDecimalMarker = RegExp(
    r'\b(?:KWD|BHD|OMR|JOD|TND|LYD|IQD|KD|BD)\b|د\.ك|ب\.د|ر\.ع',
  );
  static final RegExp _twoDecimalAmount = RegExp(
    r'(?<=\d)([.,])\d{2}(?!\d|[.,]\d)',
  );
  static final RegExp _groupedInteger = RegExp(
    r'(?<![\d.,])\d{1,3}(?:[,.]\d{3})+(?!\d|[.,]\d)',
  );

  static NumberStyle infer(String text) {
    var withoutDates = text;
    for (final hit in StatementDates.findAll(text).reversed) {
      withoutDates = withoutDates.replaceRange(
        hit.start,
        hit.end,
        ' ' * (hit.end - hit.start),
      );
    }
    final separators = _twoDecimalAmount
        .allMatches(withoutDates)
        .map((match) => match.group(1)!)
        .toList();
    final commas = separators.where((separator) => separator == ',').length;
    final decimal = commas > separators.length - commas ? ',' : '.';
    if (_threeDecimalMarker.hasMatch(text)) {
      return NumberStyle(decimalSeparator: decimal, fractionDigits: 3);
    }
    if (separators.isEmpty &&
        (_zeroDecimalMarker.hasMatch(text) ||
            _groupedInteger.hasMatch(withoutDates))) {
      return const NumberStyle(fractionDigits: 0);
    }
    return NumberStyle(decimalSeparator: decimal);
  }

  /// Converts the digits/separators of one amount into a number.
  double? parseNumber(String raw) => analyze(raw)?.value;

  /// The value of one amount, whether it had a fractional part and whether
  /// it used thousands grouping ("1,490", "1 029,90", "1,24,350.00").
  ({double value, bool hasFraction, bool isGrouped})? analyze(String raw) {
    final hadSpaceGrouping = RegExp(r"\d[\s  '’]\d").hasMatch(raw);
    final cleaned = raw.replaceAll(RegExp(r"[\s  '’]"), '');
    if (cleaned.isEmpty || !RegExp(r'^\d[\d.,]*$').hasMatch(cleaned)) {
      return null;
    }
    final lastSeparator = cleaned.lastIndexOf(RegExp(r'[.,]'));
    if (lastSeparator < 0) {
      final value = double.tryParse(cleaned);
      return value == null
          ? null
          : (value: value, hasFraction: false, isGrouped: hadSpaceGrouping);
    }
    final separator = cleaned[lastSeparator];
    final fraction = cleaned.length - lastSeparator - 1;
    final isDecimal =
        fraction == 1 ||
        fraction == 2 ||
        (fraction == 3 &&
            fractionDigits == 3 &&
            separator == decimalSeparator);
    final integerDigits = cleaned.substring(
      0,
      isDecimal ? lastSeparator : cleaned.length,
    );
    final integerPart = integerDigits.replaceAll(RegExp(r'[.,]'), '');
    final number = isDecimal
        ? '$integerPart.${cleaned.substring(lastSeparator + 1)}'
        : integerPart;
    final value = double.tryParse(number);
    if (value == null) return null;
    return (
      value: value,
      hasFraction: isDecimal,
      isGrouped: hadSpaceGrouping || integerDigits.contains(RegExp(r'[.,]')),
    );
  }
}

/// One amount found in a line of statement text.
class AmountToken {
  const AmountToken({
    required this.start,
    required this.end,
    required this.value,
    required this.isNegative,
    required this.creditMarker,
    required this.debitMarker,
    required this.hasCurrency,
    required this.hasFraction,
    required this.isGrouped,
    required this.digitCount,
    this.currencyText,
  });

  /// The currency symbol or code printed next to the amount, if any.
  final String? currencyText;

  final int start;
  final int end;
  final double value;
  final bool isNegative;
  final bool creditMarker;
  final bool debitMarker;
  final bool hasCurrency;
  final bool hasFraction;
  final bool isGrouped;
  final int digitCount;

  /// Whether this is clearly money rather than a store number, reference or
  /// phone fragment.
  bool isStrong(NumberStyle style) {
    if (hasCurrency || isGrouped) return digitCount <= 15;
    if (style.fractionDigits == 0) return !hasFraction && digitCount <= 7;
    return hasFraction && digitCount <= 12;
  }
}

class AmountScanner {
  AmountScanner._();

  static const _codes =
      'USD|EUR|GBP|INR|JPY|CNY|RMB|KRW|AUD|CAD|NZD|SGD|HKD|CHF|SEK|NOK|DKK|'
      'PLN|CZK|HUF|RUB|TRY|BRL|MXN|ZAR|AED|SAR|QAR|KWD|BHD|OMR|IDR|MYR|THB|'
      'VND|PHP|ILS|EGP|NGN|KES|ARS|CLP|COP|PEN|TWD|PKR|BDT|LKR|UAH|RON';
  static final RegExp _token = RegExp(
    r"(?<![\p{L}\p{N}*#@/+\-.,'’_])"
    r'([-−+(])?\s?'
    r'((?:\p{Sc}|(?:' +
        _codes +
        r')(?![\p{L}])|Rs\.?|Rp\.?|R\$|kr\.?|zł|Kč|Ft)\s?)?'
        r'(\d{1,2}(?:,\d{2})+,\d{3}(?:\.\d{1,2})?'
        r'|\d{1,3}(?:[   ]\d{3})+(?:[.,]\d{1,3})?'
        r"|\d{1,3}(?:[.,'’]\d{3})+(?:[.,]\d{1,3})?"
        r'|\d+(?:[.,]\d{1,3})?)'
        r'(\))?(-(?=\s|$))?'
        r'(\s?(?:\p{Sc}|円|원|元|руб\.?|₽|kr\.?|zł|Kč|Ft|Rp|лв|TL|(?:' +
        _codes +
        r')(?![\p{L}])))?'
        r'(\s?(?:CR|DR|Cr|Dr|cr|dr)(?![\p{L}]))?'
        r'(?![\p{L}\p{N}@%]|/\d|-\d|[.,]\d)',
    unicode: true,
  );

  static List<AmountToken> scan(String text, NumberStyle style) {
    final tokens = <AmountToken>[];
    for (final match in _token.allMatches(text)) {
      final digits = match.group(3)!;
      final parsed = style.analyze(digits);
      if (parsed == null) continue;
      final sign = match.group(1);
      final marker = match.group(7)?.trim().toUpperCase();
      tokens.add(
        AmountToken(
          start: match.start,
          end: match.end,
          value: parsed.value,
          isNegative:
              sign == '-' ||
              sign == '−' ||
              (sign == '(' && match.group(4) != null) ||
              match.group(5) != null,
          creditMarker: marker == 'CR',
          debitMarker: marker == 'DR',
          hasCurrency: match.group(2) != null || match.group(6) != null,
          hasFraction: parsed.hasFraction,
          isGrouped: parsed.isGrouped,
          digitCount: digits.replaceAll(RegExp(r'\D'), '').length,
          currencyText: (match.group(2) ?? match.group(6))?.trim(),
        ),
      );
    }
    return tokens;
  }
}

/// Works out which currency a statement is in from the symbols and codes
/// printed beside its amounts.
class StatementCurrency {
  StatementCurrency._();

  /// Symbols shared by several currencies list the most common one first.
  static const Map<String, List<String>> _markers = {
    r'$': ['USD', 'CAD', 'AUD', 'NZD', 'SGD', 'HKD', 'MXN', 'ARS', 'CLP', 'COP', 'TWD'],
    'US\$': ['USD'],
    '€': ['EUR'],
    '£': ['GBP'],
    '₹': ['INR'],
    'Rs': ['INR', 'PKR', 'LKR', 'NPR'],
    'Rs.': ['INR', 'PKR', 'LKR', 'NPR'],
    '¥': ['JPY', 'CNY'],
    '円': ['JPY'],
    '元': ['CNY'],
    'RMB': ['CNY'],
    '₩': ['KRW'],
    '원': ['KRW'],
    '₽': ['RUB'],
    'руб': ['RUB'],
    'руб.': ['RUB'],
    'R\$': ['BRL'],
    'Rp': ['IDR'],
    'Rp.': ['IDR'],
    'kr': ['SEK', 'NOK', 'DKK', 'ISK'],
    'kr.': ['DKK', 'SEK', 'NOK', 'ISK'],
    'zł': ['PLN'],
    'Kč': ['CZK'],
    'Ft': ['HUF'],
    '₺': ['TRY'],
    'TL': ['TRY'],
    '₫': ['VND'],
    '₱': ['PHP'],
    '₪': ['ILS'],
    '฿': ['THB'],
    '₦': ['NGN'],
    '₴': ['UAH'],
    '₸': ['KZT'],
    '₡': ['CRC'],
    'лв': ['BGN'],
    '৳': ['BDT'],
  };

  /// The statement's currency when most marked amounts agree, otherwise
  /// null. Shared symbols ("\$", "kr", "¥") resolve to [preferredCode] when
  /// it is one of their currencies.
  static String? detect(
    Iterable<String?> markers, {
    required String preferredCode,
    required Set<String> supportedCodes,
  }) {
    final counts = <String, int>{};
    var total = 0;
    for (final raw in markers) {
      final marker = raw?.trim();
      if (marker == null || marker.isEmpty) continue;
      final upper = marker.toUpperCase();
      final candidates =
          _markers[marker] ??
          (supportedCodes.contains(upper) ? [upper] : null);
      if (candidates == null) continue;
      final code = candidates.contains(preferredCode)
          ? preferredCode
          : candidates.first;
      if (!supportedCodes.contains(code)) continue;
      counts.update(code, (count) => count + 1, ifAbsent: () => 1);
      total++;
    }
    if (total == 0) return null;
    final best = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return best.value / total >= 0.6 ? best.key : null;
  }

  /// Currency markers beside every amount in [text].
  static List<String?> markersIn(String text) {
    final style = NumberStyle.infer(text);
    return [
      for (final token in AmountScanner.scan(text, style))
        if (token.currencyText != null) token.currencyText,
    ];
  }

  /// Values of a "Currency" column in spreadsheet rows, when there is one.
  static List<String> columnValues(List<List<String>> rows) {
    final header = RegExp(
      r'^(?:currency|ccy|curr|währung|moneda|devise|valuta|valuuta|valute|para birimi|mata uang|валюта|通貨|货币|幣別|통화|العملة)\b',
      caseSensitive: false,
    );
    for (var rowIndex = 0; rowIndex < rows.length && rowIndex < 25; rowIndex++) {
      final row = rows[rowIndex];
      final column = row.indexWhere((cell) => header.hasMatch(cell.trim()));
      if (column < 0) continue;
      return [
        for (final data in rows.skip(rowIndex + 1))
          if (column < data.length && data[column].trim().isNotEmpty)
            data[column].trim(),
      ];
    }
    return const [];
  }
}
