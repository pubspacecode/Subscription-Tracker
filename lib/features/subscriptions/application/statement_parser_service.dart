import 'dart:io';
import 'dart:ui' show PlatformDispatcher;
import '../../../../core/constants/parsing_constants.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart'
    hide TextLine;
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart' as pdfx;
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../data/service_model.dart';
import '../data/subscription_model.dart';
import '../data/service_repository.dart';
import 'merchant_normalizer.dart';
import 'recurrence_detector.dart';
import 'statement_formats.dart';
import 'statement_models.dart';

export 'statement_models.dart';

final statementParserServiceProvider = Provider<StatementParserService>((ref) {
  return StatementParserService(ref.read(serviceRepositoryProvider));
});

/// An error that can safely be shown to someone importing a statement.
class StatementImportException implements Exception {
  const StatementImportException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The outcome of an on-device import. Keeping the transaction count lets the
/// UI distinguish a file that could not be read from one that was read but did
/// not contain a recurring charge.
class StatementImportResult {
  const StatementImportResult({
    required this.transactions,
    required this.subscriptions,
    required this.isDirectSubscriptionList,
    this.currencyMarkers = const [],
  });

  final List<Transaction> transactions;
  final List<DetectedSubscription> subscriptions;
  final bool isDirectSubscriptionList;

  /// Currency symbols/codes found beside amounts or in a currency column.
  /// Resolve with [StatementCurrency.detect] against the user's currency.
  final List<String?> currencyMarkers;
}

class _SpreadsheetImport {
  const _SpreadsheetImport({
    required this.transactions,
    required this.subscriptions,
    this.currencyMarkers = const [],
  });

  final List<Transaction> transactions;
  final List<DetectedSubscription> subscriptions;
  final List<String?> currencyMarkers;
}

class _PositionedText {
  const _PositionedText({
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final String text;
  final double left;
  final double top;
  final double width;
  final double height;

  double get centerY => top + (height / 2);
}

class _IosDocumentExtraction {
  const _IosDocumentExtraction({
    this.transactionsByPage = const {},
    this.textByPage = const {},
    this.dateRowsByPage = const {},
  });

  final Map<int, List<Transaction>> transactionsByPage;
  final Map<int, String> textByPage;
  final Map<int, int> dateRowsByPage;
}

class StatementParserService {
  static const _documentIntelligenceChannel = MethodChannel(
    'com.mb.pm.subscriptiontracker/document_intelligence',
  );

  final ServiceRepository _serviceRepository;

  /// Set while one PDF is read, so every page uses the same number format,
  /// date order and statement year.
  _FileContext? _fileContext;

  /// Text of the last PDF read, kept only until its currency is detected.
  String _lastPdfText = '';

  StatementParserService(this._serviceRepository);

  Future<StatementImportResult?> pickAndParseFile({
    Future<void> Function()? onFileSelected,
  }) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        withData: false,
        allowedExtensions: ['pdf', 'csv', 'xlsx'],
      );

      if (result != null && result.files.single.path != null) {
        await onFileSelected?.call();
        final file = File(result.files.single.path!);
        if (await file.length() > 20 * 1024 * 1024) {
          throw const FormatException('Choose a statement smaller than 20 MB.');
        }
        final extension = result.files.single.extension?.toLowerCase();

        List<Transaction> transactions = [];
        List<DetectedSubscription> directSubscriptions = [];
        var currencyMarkers = <String?>[];
        if (extension == 'pdf') {
          transactions = await parsePdfFile(file);
          currencyMarkers = StatementCurrency.markersIn(_lastPdfText);
          _lastPdfText = '';
        } else if (extension == 'csv') {
          final text = file.readAsStringSync();
          final rows = _readCsvRows(text);
          directSubscriptions = parseSubscriptionListRows(rows);
          transactions = parseSpreadsheetRows(rows);
          currencyMarkers = [
            ...StatementCurrency.markersIn(text),
            ...StatementCurrency.columnValues(rows),
          ];
        } else if (extension == 'xlsx') {
          final import = _parseXlsxImport(await file.readAsBytes());
          transactions = import.transactions;
          directSubscriptions = import.subscriptions;
          currencyMarkers = import.currencyMarkers;
        }

        if (transactions.isEmpty && extension == 'pdf') {
          throw const StatementImportException(
            'No transactions could be read from this PDF. Use an unlocked, text-based bank statement; scanned PDFs need to be imported as images for now.',
          );
        }
        if (directSubscriptions.isNotEmpty) {
          return StatementImportResult(
            transactions: const [],
            subscriptions: directSubscriptions,
            isDirectSubscriptionList: true,
            currencyMarkers: currencyMarkers,
          );
        }
        if (transactions.isEmpty) {
          throw const StatementImportException(
            'No transaction rows could be identified. Import a bank statement with dates, merchant names and debit amounts, or a subscription list with Name, Amount, Billing Cycle and Next Renewal Date columns.',
          );
        }
        return StatementImportResult(
          transactions: transactions,
          subscriptions: analyzeRecurrence(transactions),
          isDirectSubscriptionList: false,
          currencyMarkers: currencyMarkers,
        );
      }
    } catch (_) {
      rethrow;
    }
    return null;
  }

  /// Parses a PDF entirely on-device. Public primarily so the full PDF path
  /// can be covered by integration and regression tests without a file picker.
  Future<List<Transaction>> parsePdfFile(File file) => _parsePDF(file);

  Future<List<Transaction>> _parsePDF(File file) async {
    PdfDocument? document;
    try {
      final iosExtraction = await _extractIosStructuredTransactions(file);
      document = PdfDocument(inputBytes: file.readAsBytesSync());
      final PdfTextExtractor extractor = PdfTextExtractor(document);
      _lastPdfText = [
          for (var page = 0; page < document.pages.count; page++) ...[
            extractor.extractText(
              startPageIndex: page,
              endPageIndex: page,
              layoutText: true,
            ),
            iosExtraction.textByPage[page] ?? '',
          ],
        ].join('\n');
      _fileContext = _contextFor(_lastPdfText);
      final transactions = <Transaction>[];
      final weakPages = <int>[];

      // PDF text is evaluated page-by-page. A handful of readable rows must
      // not prevent OCR from repairing the remaining pages.
      for (var pageIndex = 0; pageIndex < document.pages.count; pageIndex++) {
        final text = extractor.extractText(
          startPageIndex: pageIndex,
          endPageIndex: pageIndex,
          layoutText: true,
        );
        final visionText = iosExtraction.textByPage[pageIndex] ?? '';
        final pageTransactions = _mergeTransactionSources([
          iosExtraction.transactionsByPage[pageIndex] ?? const [],
          parseText(visionText),
          parseText(text),
          _transactionsFromPdfWords(
            extractor.extractTextLines(
              startPageIndex: pageIndex,
              endPageIndex: pageIndex,
            ),
          ),
        ]);
        transactions.addAll(pageTransactions);
        if (_needsOcr(
          [text, visionText],
          pageTransactions,
          structuredDateRows: iosExtraction.dateRowsByPage[pageIndex] ?? 0,
        )) {
          weakPages.add(pageIndex + 1);
        }
      }

      document.dispose();
      document = null;

      if (weakPages.isNotEmpty) {
        final ocrTransactions = await _ocrPdfPages(file, weakPages);
        return _mergeTransactionSources([transactions, ocrTransactions]);
      }
      return transactions;
    } on StatementImportException {
      rethrow;
    } catch (error, stackTrace) {
      debugPrint('PDF parsing failed: $error\n$stackTrace');
      throw const StatementImportException(
        'Unable to read this PDF. Use an unlocked text PDF or scan a photo instead.',
      );
    } finally {
      _fileContext = null;
      document?.dispose();
    }
  }

  /// File-wide reading decisions from all of a PDF's text. The date order is
  /// only fixed when enough rows were readable to decide it; scanned pages
  /// otherwise decide it after OCR.
  _FileContext _contextFor(String text) {
    final style = NumberStyle.infer(text);
    final rows = _rowsFromText(text, style);
    final order = rows.length >= 2 ? _resolveDateOrder(rows) : null;
    return _FileContext(
      style: style,
      order: order,
      anchor: _latestDate(
        [...StatementDates.findAll(text), ...rows.map((row) => row.date)],
        order ?? _regionDateOrder(),
      ),
    );
  }

  Future<_IosDocumentExtraction> _extractIosStructuredTransactions(
    File file,
  ) async {
    if (!Platform.isIOS) return const _IosDocumentExtraction();
    try {
      final response = await _documentIntelligenceChannel
          .invokeMapMethod<String, dynamic>('extractDocumentTables', {
            'path': file.path,
          });
      if (response?['available'] != true) {
        return const _IosDocumentExtraction();
      }
      final transactionsByPage = <int, List<Transaction>>{};
      final textByPage = <int, String>{};
      final dateRowsByPage = <int, int>{};
      final pages = response?['pages'];
      if (pages is List) {
        for (final rawPage in pages) {
          if (rawPage is! Map) continue;
          final page = rawPage['page'];
          final text = rawPage['text'];
          if (page is int && text is String) textByPage[page] = text;
        }
      }
      final tables = response?['tables'];
      if (tables is List) {
        for (final rawTable in tables) {
          if (rawTable is! Map) continue;
          final page = rawTable['page'];
          final rawRows = rawTable['rows'];
          if (page is! int || rawRows is! List) continue;
          final rows = rawRows
              .whereType<List>()
              .map((row) => row.map((cell) => cell?.toString() ?? '').toList())
              .toList();
          final datedRows = rows
              .where((row) => row.any((cell) => StatementDates.containsDate(cell)))
              .length;
          dateRowsByPage.update(
            page,
            (count) => count + datedRows,
            ifAbsent: () => datedRows,
          );
          final transactions = parseSpreadsheetRows(rows);
          if (transactions.isNotEmpty) {
            transactionsByPage
                .putIfAbsent(page, () => <Transaction>[])
                .addAll(transactions);
          }
        }
      }
      return _IosDocumentExtraction(
        transactionsByPage: transactionsByPage,
        textByPage: textByPage,
        dateRowsByPage: dateRowsByPage,
      );
    } on MissingPluginException {
      return const _IosDocumentExtraction();
    } on PlatformException catch (error) {
      debugPrint('iOS structured document recognition unavailable: $error');
      return const _IosDocumentExtraction();
    }
  }

  bool _needsOcr(
    Iterable<String> extractedTexts,
    List<Transaction> transactions, {
    required int structuredDateRows,
  }) {
    final contents = extractedTexts.map((text) => text.trim()).toList();
    final longestContentLength = contents.fold<int>(
      0,
      (length, content) => content.length > length ? content.length : length,
    );
    if (longestContentLength < 80 && transactions.isEmpty) return true;
    final textDateCount = contents.fold<int>(0, (highest, content) {
      final count = StatementDates.findAll(content).length;
      return count > highest ? count : highest;
    });
    final expectedRows = textDateCount > structuredDateRows
        ? textDateCount
        : structuredDateRows;
    if (expectedRows < 2) {
      return transactions.isEmpty && longestContentLength < 300;
    }
    final requiredCoverage = (expectedRows * 0.75).ceil();
    return transactions.length < requiredCoverage;
  }

  List<Transaction> _transactionsFromPdfWords(List<TextLine> lines) {
    final words = <_PositionedText>[];
    for (final line in lines) {
      for (final word in line.wordCollection) {
        final text = word.text.trim();
        if (text.isEmpty) continue;
        words.add(
          _PositionedText(
            text: text,
            left: word.bounds.left,
            top: word.bounds.top,
            width: word.bounds.width,
            height: word.bounds.height,
          ),
        );
      }
    }
    return _transactionsFromPositionedText(words);
  }

  List<Transaction> _transactionsFromPositionedText(
    List<_PositionedText> items,
  ) {
    if (items.isEmpty) return const [];
    final sorted = [...items]
      ..sort((a, b) {
        final vertical = a.centerY.compareTo(b.centerY);
        return vertical != 0 ? vertical : a.left.compareTo(b.left);
      });
    final rows = <List<_PositionedText>>[];
    for (final item in sorted) {
      List<_PositionedText>? closest;
      var closestDistance = double.infinity;
      for (final row in rows.reversed.take(4)) {
        final rowCenter =
            row.map((entry) => entry.centerY).reduce((a, b) => a + b) /
            row.length;
        final tolerance = [
          item.height * 0.7,
          ...row.map((entry) => entry.height * 0.7),
          3.0,
        ].reduce((a, b) => a > b ? a : b);
        final distance = (rowCenter - item.centerY).abs();
        if (distance <= tolerance && distance < closestDistance) {
          closest = row;
          closestDistance = distance;
        }
      }
      if (closest == null) {
        rows.add([item]);
      } else {
        closest.add(item);
      }
    }

    final reconstructed = rows
        .map((row) {
          row.sort((a, b) => a.left.compareTo(b.left));
          return row.map((item) => item.text).join(' ');
        })
        .join('\n');
    return parseText(reconstructed);
  }

  /// Render only pages whose native text produced poor transaction coverage.
  /// Pages are handled one at a time to keep memory bounded on long statements.
  Future<List<Transaction>> _ocrPdfPages(
    File file,
    List<int> pageNumbers,
  ) async {
    pdfx.PdfDocument? document;
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      document = await pdfx.PdfDocument.openFile(file.path);
      if (document.pagesCount > 100) {
        throw const StatementImportException(
          'This statement has more than 100 pages. Export a smaller date range and try again.',
        );
      }
      final tempDirectory = await getTemporaryDirectory();
      final transactions = <Transaction>[];
      for (final pageNumber in pageNumbers) {
        if (pageNumber < 1 || pageNumber > document.pagesCount) continue;
        final page = await document.getPage(pageNumber);
        File? rendered;
        try {
          final image = await page.render(
            width: page.width * 1.75,
            height: page.height * 1.75,
            format: pdfx.PdfPageImageFormat.png,
            backgroundColor: '#FFFFFF',
          );
          if (image == null) continue;
          rendered = File(
            '${tempDirectory.path}/subscription_statement_${DateTime.now().microsecondsSinceEpoch}_$pageNumber.png',
          );
          await rendered.writeAsBytes(image.bytes, flush: true);
          final recognized = await recognizer.processImage(
            InputImage.fromFilePath(rendered.path),
          );
          final positioned = <_PositionedText>[];
          for (final block in recognized.blocks) {
            for (final line in block.lines) {
              final bounds = line.boundingBox;
              positioned.add(
                _PositionedText(
                  text: line.text,
                  left: bounds.left,
                  top: bounds.top,
                  width: bounds.width,
                  height: bounds.height,
                ),
              );
            }
          }
          transactions.addAll(
            _mergeTransactionSources([
              parseText(recognized.text),
              _transactionsFromPositionedText(positioned),
            ]),
          );
        } finally {
          await page.close();
          if (rendered != null && await rendered.exists()) {
            await rendered.delete();
          }
        }
      }
      return transactions;
    } on StatementImportException {
      rethrow;
    } catch (_) {
      throw const StatementImportException(
        'Unable to read this scanned PDF. Try a clearer export or import a CSV/Excel statement instead.',
      );
    } finally {
      await recognizer.close();
      await document?.close();
    }
  }

  /// Reads statement text (PDF text layer, OCR or pasted text) into
  /// transactions. Dates, number format and money direction are decided
  /// across the whole text, not per line.
  List<Transaction> parseText(String text) {
    final context = _fileContext;
    final style = context?.style ?? NumberStyle.infer(text);
    final rows = _rowsFromText(text, style);
    return _finalizeRows(
      rows,
      contextDates: context == null ? StatementDates.findAll(text) : const [],
    );
  }

  List<_RawRow> _rowsFromText(String text, NumberStyle style) {
    final lines = text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final linesStartingWithDate = lines.where((line) {
      final hits = StatementDates.findAll(line);
      return hits.isNotEmpty && hits.first.start == 0;
    }).length;
    // Card statements often print "Jan 03" or "03/01" without a year. Only
    // look for those when rows do not carry full dates, so amounts such as
    // "12.10" are never mistaken for dates.
    final allowYearless = linesStartingWithDate < 2;

    DateHit? dateAt(String line, List<DateHit> hits) {
      if (hits.isNotEmpty) return hits.first;
      return allowYearless ? StatementDates.yearlessAtStart(line) : null;
    }

    final rows = <_RawRow>[];
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      final hits = StatementDates.findAll(line);
      final hit = dateAt(line, hits);
      if (hit == null) continue;

      final sameLine = _rowFromLine(line, hit, hits, style);
      if (sameLine != null) {
        rows.add(sameLine);
        continue;
      }

      // Older PDFs extract each table cell onto its own line:
      // date -> description -> amount. Only use this when the date stands
      // alone on its line.
      final rest = _maskDates(line, hits, hit).substring(hit.end).trim();
      if (rest.contains(RegExp(r'\p{L}{3,}', unicode: true))) continue;
      String? description;
      AmountToken? amount;
      for (var next = 1; next <= 4 && index + next < lines.length; next++) {
        final candidate = lines[index + next];
        if (StatementDates.findAll(candidate).isNotEmpty ||
            (allowYearless &&
                StatementDates.yearlessAtStart(candidate) != null)) {
          break;
        }
        final tokens = AmountScanner.scan(candidate, style)
            .where((token) => token.isStrong(style))
            .toList();
        final onlyAmount =
            tokens.length == 1 &&
            candidate
                .replaceRange(tokens.single.start, tokens.single.end, '')
                .trim()
                .isEmpty;
        if (amount == null && onlyAmount) {
          amount = tokens.single;
          continue;
        }
        if (description == null && _looksLikeDescription(candidate)) {
          description = candidate;
        }
      }
      if (description != null && amount != null && amount.value > 0) {
        rows.add(
          _RawRow(
            date: hit,
            description: description,
            amount: amount.value,
            negative: amount.isNegative,
            credit: amount.creditMarker
                ? true
                : (amount.debitMarker ? false : null),
          ),
        );
      }
    }
    return rows;
  }

  static String _maskDates(String line, List<DateHit> hits, DateHit primary) {
    var masked = line;
    for (final hit in {...hits, primary}) {
      masked = masked.replaceRange(
        hit.start,
        hit.end,
        ' ' * (hit.end - hit.start),
      );
    }
    return masked;
  }

  /// One table row such as "22/09/2026 22/09/2026 NETFLIX.COM 15.99 1,200.01".
  /// The amount is the first clear money value in the run of numbers at the
  /// end of the row; a following value in that run is the running balance.
  _RawRow? _rowFromLine(
    String line,
    DateHit hit,
    List<DateHit> hits,
    NumberStyle style,
  ) {
    final remainder = _maskDates(line, hits, hit).substring(hit.end);
    final tokens = AmountScanner.scan(remainder, style);
    if (tokens.isEmpty) return null;

    final runs = <List<AmountToken>>[];
    for (final token in tokens) {
      final previous = runs.isEmpty ? null : runs.last.last;
      final between = previous == null
          ? null
          : remainder.substring(previous.end, token.start);
      if (between != null && RegExp(r'^[\s|:;]*$').hasMatch(between)) {
        runs.last.add(token);
      } else {
        runs.add([token]);
      }
    }
    final run = runs.lastWhere(
      (candidate) => candidate.any((token) => token.isStrong(style)),
      orElse: () => const [],
    );
    if (run.isEmpty) return null;
    final amountIndex = run.indexWhere((token) => token.isStrong(style));
    final amount = run[amountIndex];
    if (amount.value <= 0) return null;
    final later = run
        .skip(amountIndex + 1)
        .where((token) => token.isStrong(style))
        .toList();
    final balance = later.isEmpty
        ? null
        : later.last.value * (later.last.isNegative ? -1 : 1);

    final description = remainder
        .substring(0, amount.start)
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s|:;,\-–]+|[\s|:;,\-–]+$'), '')
        .trim();
    if (!_looksLikeDescription(description)) return null;
    return _RawRow(
      date: hit,
      description: description,
      amount: amount.value,
      negative: amount.isNegative,
      credit: amount.creditMarker
          ? true
          : (amount.debitMarker ? false : null),
      balance: balance,
    );
  }

  /// Money coming in. Matched case-insensitively against descriptions.
  static final RegExp _incomeWords = RegExp(
    r'salary|payroll|\bwages?\b|gehalt|\blohn\b|salaire|sueldo|nómina|nomina|'
    r'salário|stipendio|loon|lön|lønn|palkka|pensja|wynagrodzenie|maaş|gaji|'
    r'給与|給料|급여|월급|工资|薪资|зарплат|заработн|refund|reversal|cashback|'
    r'interest credit|dividend|remboursement|erstattung|rückerstattung|'
    r'reembolso|rimborso|返金|환불|退款|возврат',
    caseSensitive: false,
  );

  /// Turns raw rows into transactions once the whole file has been seen:
  /// fixes the day/month order, fills in missing years and works out which
  /// rows are money in and which are money out.
  List<Transaction> _finalizeRows(
    List<_RawRow> rows, {
    List<DateHit> contextDates = const [],
  }) {
    if (rows.isEmpty) return const [];
    final context = _fileContext;
    final order = context?.order ?? _resolveDateOrder(rows);
    final anchor =
        context?.anchor ??
        _latestDate([...contextDates, ...rows.map((row) => row.date)], order);
    int yearFor(int month, int day) {
      final reference = anchor ?? DateTime.now();
      final candidate = DateTime(reference.year, month, day);
      return candidate.difference(reference).inDays > 45
          ? reference.year - 1
          : reference.year;
    }

    // A running balance shows the direction exactly: it falls after a
    // payment and rises after a deposit. Compare each row with the row
    // before it in time, which is the next row when the statement lists the
    // newest transactions first.
    final firstDate = rows.first.date.resolve(order, yearFor: yearFor);
    final lastDate = rows.last.date.resolve(order, yearFor: yearFor);
    final newestFirst =
        firstDate != null && lastDate != null && firstDate.isAfter(lastDate);
    final directions = List<bool?>.generate(rows.length, (index) {
      final row = rows[index];
      if (row.credit != null || row.balance == null) return row.credit;
      final earlier = newestFirst ? index + 1 : index - 1;
      if (earlier < 0 || earlier >= rows.length) return null;
      final previous = rows[earlier].balance;
      if (previous == null) return null;
      const tolerance = 0.011;
      if ((row.balance! - (previous - row.amount)).abs() < tolerance) {
        return false;
      }
      if ((row.balance! - (previous + row.amount)).abs() < tolerance) {
        return true;
      }
      return null;
    });

    // With signed amounts, the more common sign is spending: bank exports
    // show payments as negative, card statements show them as positive.
    final undecided = [
      for (var index = 0; index < rows.length; index++)
        if (directions[index] == null) rows[index],
    ];
    final negatives = undecided.where((row) => row.negative).length;
    final positives = undecided.length - negatives;
    final mixedSigns = negatives > 0 && positives > 0;
    final spendingIsNegative = negatives >= positives;

    final transactions = <Transaction>[];
    for (var index = 0; index < rows.length; index++) {
      final row = rows[index];
      final date = row.date.resolve(order, yearFor: yearFor);
      if (date == null) continue;
      var isCredit =
          directions[index] ??
          (mixedSigns && row.negative != spendingIsNegative);
      if (directions[index] == null && _incomeWords.hasMatch(row.description)) {
        isCredit = true;
      }
      transactions.add(
        Transaction(
          date: date,
          description: row.description,
          amount: row.amount,
          isCredit: isCredit,
        ),
      );
    }
    return transactions;
  }

  static DateTime? _latestDate(Iterable<DateHit> hits, DateOrder order) {
    DateTime? latest;
    for (final hit in hits) {
      if (hit.year == null) continue;
      final date = hit.resolve(order);
      if (date != null && (latest == null || date.isAfter(latest))) {
        latest = date;
      }
    }
    return latest;
  }

  /// Decides whether 01/02/2026 means 1 February or 2 January for this file.
  /// Any date with a part above 12 settles it. Otherwise the reading that
  /// keeps rows in date order wins, then the one that finds more repeating
  /// payments, then the device region.
  DateOrder _resolveDateOrder(List<_RawRow> rows) {
    var dayVotes = 0;
    var monthVotes = 0;
    for (final row in rows) {
      final first = row.date.first;
      final second = row.date.second;
      if (first == null || second == null) continue;
      if (first > 12 && second <= 12) dayVotes++;
      if (second > 12 && first <= 12) monthVotes++;
    }
    if (dayVotes != monthVotes) {
      return dayVotes > monthVotes ? DateOrder.dayFirst : DateOrder.monthFirst;
    }
    final fallback = _regionDateOrder();
    if (!rows.any((row) => row.date.isAmbiguousNumeric)) return fallback;

    List<Transaction> readAs(DateOrder order) => [
      for (final row in rows)
        if (row.date.resolve(order, yearFor: (_, _) => DateTime.now().year)
            case final date?)
          Transaction(
            date: date,
            description: row.description,
            amount: row.amount,
          ),
    ];
    double ordered(List<Transaction> list) {
      if (list.length < 3) return 1;
      var rising = 0;
      var falling = 0;
      for (var index = 1; index < list.length; index++) {
        final change = list[index].date.compareTo(list[index - 1].date);
        if (change >= 0) rising++;
        if (change <= 0) falling++;
      }
      final pairs = list.length - 1;
      return (rising > falling ? rising : falling) / pairs;
    }

    final dayFirst = readAs(DateOrder.dayFirst);
    final monthFirst = readAs(DateOrder.monthFirst);
    final orderedDay = ordered(dayFirst);
    final orderedMonth = ordered(monthFirst);
    if ((orderedDay - orderedMonth).abs() >= 0.15) {
      return orderedDay > orderedMonth
          ? DateOrder.dayFirst
          : DateOrder.monthFirst;
    }
    final services = _serviceRepository.getAllServices();
    int series(List<Transaction> list) => RecurrenceDetector(services)
        .detect(list)
        .where((subscription) => !subscription.isPossible)
        .length;
    final seriesDay = series(dayFirst);
    final seriesMonth = series(monthFirst);
    if (seriesDay != seriesMonth) {
      return seriesDay > seriesMonth ? DateOrder.dayFirst : DateOrder.monthFirst;
    }
    return fallback;
  }

  static DateOrder _regionDateOrder() {
    const monthFirstRegions = {
      'US', 'PH', 'CA', 'FM', 'MH', 'PW', 'BZ', 'GU', 'PR', 'AS', 'VI', 'UM',
    };
    final region = PlatformDispatcher.instance.locale.countryCode;
    return monthFirstRegions.contains(region)
        ? DateOrder.monthFirst
        : DateOrder.dayFirst;
  }


  double? _parseAmount(String value) {
    final original = value.trim();
    if (original.isEmpty || StatementDates.containsDate(original)) return null;

    final hadCurrencyMarker = RegExp(
      r'INR|USD|EUR|GBP|₹|\$|€|£|¥',
      caseSensitive: false,
    ).hasMatch(original);
    var cleaned = original
        .replaceAll(RegExp(r'INR|USD|EUR|GBP|CR|DR', caseSensitive: false), '')
        .replaceAll(RegExp(r'[₹\$€£¥]'), '')
        .replaceAll('−', '-')
        .trim();
    if (cleaned.isEmpty) return null;

    // A Vision/OCR table cell can contain multiple adjacent columns, such as
    // "499.00 84,120.50". Removing all whitespace used to concatenate those
    // values into a huge, but valid-looking, subscription amount. Evaluate
    // each numeric candidate separately instead. Space-grouped thousands
    // remain supported.
    final spaceGroupedAmount = RegExp(
      r'^[-+]?\(?\d{1,3}(?:\s\d{3})+(?:[,.]\d{2})?\)?$',
    );
    if (spaceGroupedAmount.hasMatch(cleaned)) {
      cleaned = cleaned.replaceAll(RegExp(r'\s'), '');
    } else {
      final numericParts = RegExp(
        r'[-+]?\(?\d+(?:[,.]\d+)*\)?',
      ).allMatches(cleaned).toList();
      if (numericParts.length > 1) {
        for (final numericPart in numericParts) {
          final candidate = _parseAmount(numericPart.group(0)!);
          if (candidate != null && candidate > 0) return candidate;
        }
        return null;
      }
      if (numericParts.isEmpty) return null;
      final match = numericParts.single;
      if (cleaned.substring(0, match.start).trim().isNotEmpty ||
          cleaned.substring(match.end).trim().isNotEmpty) {
        return null;
      }
      cleaned = match.group(0)!;
    }

    final unsigned = cleaned.replaceAll(RegExp(r'[-+()]'), '');
    final integerPart = unsigned.split(RegExp(r'[,.]')).first;
    final digitCount = unsigned.replaceAll(RegExp(r'\D'), '').length;
    final hasDecimalOrGrouping =
        unsigned.contains(',') || unsigned.contains('.');
    // Long bare numbers in statements are overwhelmingly transaction IDs,
    // UTRs, account numbers or references—not charges.
    if (!hadCurrencyMarker && !hasDecimalOrGrouping && digitCount >= 9) {
      return null;
    }
    // Even when OCR adds a decimal suffix, an ungrouped 11+ digit integer is
    // much more likely to be an identifier than a consumer subscription fee.
    if (!hadCurrencyMarker && integerPart.length > 10) return null;

    cleaned = cleaned.replaceAll(RegExp(r'[()]'), '');
    final lastComma = cleaned.lastIndexOf(',');
    final lastDot = cleaned.lastIndexOf('.');
    if (lastComma >= 0 && lastDot >= 0) {
      final decimal = lastComma > lastDot ? ',' : '.';
      cleaned = cleaned.replaceAll(decimal == ',' ? '.' : ',', '');
      cleaned = cleaned.replaceAll(decimal, '.');
    } else if (lastComma >= 0) {
      final decimals = cleaned.length - lastComma - 1;
      cleaned = decimals == 2
          ? cleaned.replaceAll(',', '.')
          : cleaned.replaceAll(',', '');
    } else if (lastDot >= 0 && cleaned.length - lastDot - 1 != 2) {
      cleaned = cleaned.replaceAll('.', '');
    }
    return double.tryParse(cleaned)?.abs();
  }

  bool _looksLikeDescription(String value) {
    final compact = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    return compact.length >= 2 &&
        compact.contains(RegExp(r'\p{L}', unicode: true)) &&
        !StatementDates.containsDate(compact);
  }

  List<List<String>> _readCsvRows(String input) {
    final lines = input.split(RegExp(r'\r\n|\n|\r'));
    final firstContentLine = lines.firstWhere(
      (line) => line.trim().isNotEmpty,
      orElse: () => '',
    );
    final delimiter = _csvDelimiter(firstContentLine);
    final fields = <List<String>>[];
    for (final line in lines) {
      if (line.isEmpty) continue;
      fields.add(_splitCsvLine(line, delimiter));
    }
    return fields;
  }

  String _csvDelimiter(String line) {
    const delimiters = [',', ';', '\t'];
    return delimiters.reduce(
      (best, candidate) =>
          _countUnquoted(line, candidate) > _countUnquoted(line, best)
          ? candidate
          : best,
    );
  }

  int _countUnquoted(String line, String delimiter) =>
      _splitCsvLine(line, delimiter).length;

  List<String> _splitCsvLine(String line, String delimiter) {
    final cells = <String>[];
    final buffer = StringBuffer();
    var quoted = false;
    for (var index = 0; index < line.length; index++) {
      final character = line[index];
      if (character == '"') {
        if (quoted && index + 1 < line.length && line[index + 1] == '"') {
          buffer.write('"');
          index++;
        } else {
          quoted = !quoted;
        }
      } else if (character == delimiter && !quoted) {
        cells.add(buffer.toString().trim());
        buffer.clear();
      } else {
        buffer.write(character);
      }
    }
    cells.add(buffer.toString().trim());
    return cells;
  }

  /// Reads an Excel workbook downloaded from Excel or Google Sheets. Every
  /// non-empty worksheet is considered because statements frequently use a
  /// separate tab for each account or month.
  List<Transaction> parseXlsxBytes(Uint8List bytes) {
    return _parseXlsxImport(bytes).transactions;
  }

  _SpreadsheetImport _parseXlsxImport(Uint8List bytes) {
    try {
      final workbook = Excel.decodeBytes(bytes);
      final transactions = <Transaction>[];
      final subscriptions = <DetectedSubscription>[];
      final currencyMarkers = <String?>[];
      for (final sheet in workbook.tables.values) {
        final rows = sheet.rows
            .map((row) => row.map(_spreadsheetCellText).toList())
            .toList();
        transactions.addAll(parseSpreadsheetRows(rows));
        subscriptions.addAll(parseSubscriptionListRows(rows));
        currencyMarkers
          ..addAll(
            StatementCurrency.markersIn(
              rows.map((row) => row.join('  ')).join('\n'),
            ),
          )
          ..addAll(StatementCurrency.columnValues(rows));
      }
      return _SpreadsheetImport(
        transactions: _deduplicateTransactions(transactions),
        subscriptions: _deduplicateSubscriptions(subscriptions),
        currencyMarkers: currencyMarkers,
      );
    } catch (_) {
      throw const StatementImportException(
        'Unable to read this Excel file. Export it as .xlsx or CSV and check that it contains date, description and amount columns.',
      );
    }
  }

  String _spreadsheetCellText(Data? cell) {
    final value = cell?.value;
    return switch (value) {
      null => '',
      TextCellValue() => value.value.text ?? '',
      DateCellValue() => value.asDateTimeLocal().toIso8601String(),
      DateTimeCellValue() => value.asDateTimeLocal().toIso8601String(),
      _ => value.toString(),
    };
  }

  /// Reads a deliberate subscription list without requiring historical
  /// payments. This is intentionally separate from statement analysis: a list
  /// containing one row per service is already the source of truth.
  List<DetectedSubscription> parseSubscriptionListRows(
    Iterable<List<String>> rows,
  ) {
    final fields = rows.toList();
    var nameColumn = -1;
    var amountColumn = -1;
    var cycleColumn = -1;
    var renewalColumn = -1;
    var headerRow = -1;

    for (
      var rowIndex = 0;
      rowIndex < fields.length && rowIndex < 25;
      rowIndex++
    ) {
      final row = fields[rowIndex];
      for (var column = 0; column < row.length; column++) {
        final header = row[column].trim().toLowerCase();
        if (RegExp(
          r'\b(?:service|subscription|merchant|name|provider)\b',
        ).hasMatch(header)) {
          nameColumn = column;
        }
        if (_isAmountHeader(header)) amountColumn = column;
        if (RegExp(
          r'\b(?:billing|cycle|frequency|period|plan)\b',
        ).hasMatch(header)) {
          cycleColumn = column;
        }
        if (RegExp(
          r'(?:next.*(?:renewal|due|payment)|renewal.*date|due.*date)',
        ).hasMatch(header)) {
          renewalColumn = column;
        }
      }
      if (nameColumn >= 0 &&
          amountColumn >= 0 &&
          cycleColumn >= 0 &&
          renewalColumn >= 0) {
        headerRow = rowIndex;
        break;
      }
    }
    if (headerRow < 0) return const [];

    final subscriptions = <DetectedSubscription>[];
    for (var rowIndex = headerRow + 1; rowIndex < fields.length; rowIndex++) {
      final row = fields[rowIndex];
      if (row.every((cell) => cell.trim().isEmpty) ||
          nameColumn >= row.length ||
          amountColumn >= row.length ||
          cycleColumn >= row.length ||
          renewalColumn >= row.length) {
        continue;
      }
      final name = row[nameColumn].trim();
      final amount = _parseAmount(row[amountColumn]);
      final cycle = _billingCycleFromText(row[cycleColumn]);
      final nextDate = _parseDate(row[renewalColumn].trim());
      if (!_looksLikeDescription(name) ||
          amount == null ||
          amount <= 0 ||
          cycle == null ||
          nextDate == null) {
        continue;
      }
      final service = _matchingService(name);
      subscriptions.add(
        DetectedSubscription(
          name: service?.name ?? name,
          amount: amount,
          billingCycle: cycle,
          nextDate: nextDate,
          lastPaymentDate: _previousPaymentDate(nextDate, cycle),
          frequencyCount: 1,
          confidence: 0.98,
          iconCodePoint: service?.iconCodePoint,
          colorValue: service?.colorValue,
        ),
      );
    }
    return subscriptions;
  }

  BillingCycle? _billingCycleFromText(String value) {
    final normalized = value.trim().toLowerCase();
    if (RegExp(r'\b(?:week|weekly|wk)\b').hasMatch(normalized)) {
      return BillingCycle.weekly;
    }
    if (RegExp(r'\b(?:month|monthly|mo)\b').hasMatch(normalized)) {
      return BillingCycle.monthly;
    }
    if (RegExp(
      r'\b(?:year|yearly|annual|annually|yr)\b',
    ).hasMatch(normalized)) {
      return BillingCycle.yearly;
    }
    return null;
  }

  DateTime _previousPaymentDate(DateTime nextDate, BillingCycle cycle) {
    return switch (cycle) {
      BillingCycle.weekly => nextDate.subtract(const Duration(days: 7)),
      BillingCycle.monthly => DateTime(
        nextDate.year,
        nextDate.month - 1,
        nextDate.day,
      ),
      BillingCycle.yearly => DateTime(
        nextDate.year - 1,
        nextDate.month,
        nextDate.day,
      ),
    };
  }

  List<DetectedSubscription> _deduplicateSubscriptions(
    Iterable<DetectedSubscription> subscriptions,
  ) {
    final seen = <String>{};
    return subscriptions.where((subscription) {
      final key =
          '${_merchantKey(subscription.name)}:${subscription.nextDate.toIso8601String()}';
      return seen.add(key);
    }).toList();
  }

  /// Converts rows from either CSV or Excel into transactions. Header names
  /// are recognised in many languages, so the column order does not matter.
  /// Separate debit/credit columns, a signed amount column or a Dr/Cr column
  /// all give the direction of each payment.
  List<Transaction> parseSpreadsheetRows(Iterable<List<String>> rows) {
    final fields = rows.toList();
    _SheetColumns? columns;
    var headerRow = -1;
    for (var rowIndex = 0; rowIndex < fields.length && rowIndex < 25; rowIndex++) {
      final candidate = _SheetColumns.fromHeader(fields[rowIndex]);
      if (candidate != null) {
        columns = candidate;
        headerRow = rowIndex;
        break;
      }
    }

    final sample = StringBuffer();
    for (final row in fields.skip(headerRow + 1).take(300)) {
      final cells = columns == null
          ? row
          : [
              for (final index in columns.amountColumns)
                if (index < row.length) row[index],
            ];
      sample.writeln(cells.join('  '));
    }
    final style = _fileContext?.style ?? NumberStyle.infer(sample.toString());

    final raw = <_RawRow>[];
    for (var rowIndex = headerRow + 1; rowIndex < fields.length; rowIndex++) {
      final row = fields[rowIndex];
      if (row.every((cell) => cell.trim().isEmpty)) continue;
      final parsed = columns == null
          ? _rowWithoutHeader(row, style)
          : columns.read(row, style, _looksLikeDescription);
      if (parsed != null) raw.add(parsed);
    }
    return _finalizeRows(raw);
  }

  /// A row from a sheet with no recognisable header: the first date cell,
  /// the first descriptive cell and the first clear money value.
  _RawRow? _rowWithoutHeader(List<String> row, NumberStyle style) {
    DateHit? date;
    var dateIndex = -1;
    for (var index = 0; index < row.length; index++) {
      date = StatementDates.parseCell(row[index]);
      if (date != null) {
        dateIndex = index;
        break;
      }
    }
    if (date == null) return null;
    AmountToken? amount;
    for (var index = 0; index < row.length && amount == null; index++) {
      if (index == dateIndex) continue;
      for (final token in AmountScanner.scan(row[index], style)) {
        if (token.isStrong(style) && token.value > 0) {
          amount = token;
          break;
        }
      }
    }
    if (amount == null) return null;
    final description = row.indexed
        .where((cell) => cell.$1 != dateIndex)
        .map((cell) => cell.$2.trim())
        .firstWhere(_looksLikeDescription, orElse: () => '');
    if (description.isEmpty) return null;
    return _RawRow(
      date: date,
      description: description,
      amount: amount.value,
      negative: amount.isNegative,
      credit: amount.creditMarker ? true : (amount.debitMarker ? false : null),
    );
  }

  bool _isAmountHeader(String header) =>
      ParsingConstants.amountKeywords.any(
        (keyword) => header.contains(keyword),
      ) ||
      RegExp(r'\b(?:debit|withdrawal|charge|paid|outflow)\b').hasMatch(header);

  List<Transaction> _deduplicateTransactions(
    Iterable<Transaction> transactions,
  ) {
    final seen = <String>{};
    return transactions.where((transaction) {
      final key =
          '${transaction.date.toIso8601String()}:${transaction.description}:${transaction.amount}';
      return seen.add(key);
    }).toList();
  }

  /// Combines independent extraction engines without erasing legitimate
  /// duplicate bank rows. For each transaction key, retain the highest number
  /// of occurrences reported by any one source rather than collapsing to one
  /// or adding the same extracted row several times.
  List<Transaction> _mergeTransactionSources(
    Iterable<List<Transaction>> sources,
  ) {
    final representatives = <String, Transaction>{};
    final maximumCounts = <String, int>{};
    for (final source in sources) {
      final sourceCounts = <String, int>{};
      for (final transaction in source) {
        final key =
            '${transaction.date.toIso8601String()}:${transaction.description.trim().toLowerCase()}:${transaction.amount.toStringAsFixed(2)}';
        representatives.putIfAbsent(key, () => transaction);
        sourceCounts.update(key, (count) => count + 1, ifAbsent: () => 1);
      }
      for (final entry in sourceCounts.entries) {
        final previous = maximumCounts[entry.key] ?? 0;
        if (entry.value > previous) maximumCounts[entry.key] = entry.value;
      }
    }

    final merged = <Transaction>[];
    for (final entry in maximumCounts.entries) {
      final transaction = representatives[entry.key]!;
      merged.addAll(List.filled(entry.value, transaction));
    }
    merged.sort((a, b) => a.date.compareTo(b.date));
    return merged;
  }

  DateTime? _parseDate(String dateStr) =>
      StatementDates.parseCell(dateStr)?.resolve(DateOrder.dayFirst);

  List<DetectedSubscription> analyzeRecurrence(List<Transaction> transactions) {
    if (transactions.isEmpty) return [];
    return RecurrenceDetector(
      _serviceRepository.getAllServices(),
    ).detect(transactions);
  }

  ServiceModel? _matchingService(
    String description, [
    List<ServiceModel>? services,
  ]) => MerchantNormalizer(
    services ?? _serviceRepository.getAllServices(),
  ).identify(description).service;

  String _merchantKey(String description) =>
      MerchantNormalizer.cleanTokens(description).join(' ');
}

/// A statement row before the file-wide decisions (date order, missing
/// years, money direction) have been made.
class _RawRow {
  _RawRow({
    required this.date,
    required this.description,
    required this.amount,
    this.negative = false,
    this.credit,
    this.balance,
  });

  final DateHit date;
  final String description;
  final double amount;

  /// The amount was printed with a minus sign or in parentheses.
  final bool negative;

  /// Known direction: true for money in, false for money out.
  final bool? credit;

  /// Running balance printed after the amount, when there is one.
  final double? balance;
}

/// Decisions shared by every page of one PDF.
class _FileContext {
  const _FileContext({required this.style, this.order, this.anchor});

  final NumberStyle style;
  final DateOrder? order;
  final DateTime? anchor;
}

enum _ColumnKind { date, valueDate, description, outflow, inflow, signed, directionFlag, balance }

/// Which spreadsheet column holds what, recognised from header names in many
/// languages.
class _SheetColumns {
  _SheetColumns._(this.kinds, this.descriptionColumn);

  final Map<int, _ColumnKind> kinds;
  final int descriptionColumn;

  static const _dateWords = [
    'date', 'fecha', 'datum', 'data', 'tarih', 'tanggal', 'dátum', 'dato',
    'pvm', 'ημερομηνία', 'дата', '日期', '日付', '날짜', 'التاريخ', '取引日',
    '利用日', 'ご利用日', '거래일', '이용일', '交易日', '記帳日', 'buchungstag',
    'valuta', 'wertstellung',
  ];
  static const _valueDateWords = ['value', 'valuta', 'wertstellung', 'valeur'];
  static const _descriptionHigh = [
    'description', 'narration', 'narrative', 'particulars', 'details',
    'merchant', 'payee', 'memo', 'remark', 'purpose', 'verwendungszweck',
    'buchungstext', 'empfänger', 'auftraggeber', 'libellé', 'libelle',
    'concepto', 'descripción', 'descripcion', 'descrizione', 'causale',
    'descrição', 'histórico', 'omschrijving', 'beschrijving', 'beskrivning',
    'beskrivelse', 'tekst', 'text', 'opis', 'açıklama', 'keterangan',
    'uraian', 'описание', 'назначение', '摘要', '内容', '取引内容', 'ご利用先',
    '利用店名', '加盟店', '商户', '交易对方', '交易描述', '내역', '거래내용',
    '가맹점', 'الوصف', 'البيان',
  ];
  static const _descriptionLow = [
    'name', 'counterparty', 'beneficiary', 'transaction', 'comercio',
    'nombre', 'reference',
  ];
  static const _outflowWords = [
    'debit', 'withdrawal', 'paid out', 'money out', 'outflow', 'spent',
    'expense', 'cargo', 'débito', 'débit', 'soll', 'belastung', 'auszahlung',
    'ausgang', 'addebito', 'uscite', 'uitgaven', 'utbetalning', 'uttag',
    'wypływ', 'obciążenie', 'borç', 'расход', 'списание', '支出', '出金',
    '引出', 'お引出し', '출금', '지출', 'سحب', 'مدين',
  ];
  static const _outflowExact = ['out', 'af', 'ut', 'dr', 'debits'];
  static const _inflowWords = [
    'credit', 'deposit', 'paid in', 'money in', 'inflow', 'income', 'abono',
    'crédito', 'crédit', 'haben', 'gutschrift', 'eingang', 'accredito',
    'entrate', 'insättning', 'wpływ', 'uznanie', 'alacak', 'приход',
    'зачисление', '收入', '入金', 'お預入れ', '입금', 'إيداع', 'دائن',
  ];
  static const _inflowExact = ['in', 'bij', 'cr', 'credits'];
  static const _signedWords = [
    'amount', 'amt', 'betrag', 'umsatz', 'montant', 'importe', 'monto',
    'importo', 'valor', 'bedrag', 'belopp', 'beløb', 'beløp', 'summa',
    'kwota', 'tutar', 'jumlah', 'сумма', '金额', '金額', '금액', 'المبلغ',
    'value', 'total', 'sum',
  ];
  static const _balanceWords = [
    'balance', 'saldo', 'solde', 'kontostand', '残高', '余额', '잔액',
    'остаток', 'الرصيد', 'balans',
  ];
  static final RegExp _identifierHeader = RegExp(
    r'\b(?:id|ref|no|number|nr|code|status|account|iban|bic|currency|cheque|check|category|rate)\b|original|foreign|\bfx\b',
  );

  static bool _hasAny(String header, List<String> words) =>
      words.any(header.contains);

  static _SheetColumns? fromHeader(List<String> row) {
    final kinds = <int, _ColumnKind>{};
    var description = -1;
    var descriptionRank = 0;
    for (var index = 0; index < row.length; index++) {
      final header = row[index].trim().toLowerCase();
      if (header.isEmpty || header.length > 40) continue;
      final isDebitCredit =
          (RegExp(r'debit|\bdr\b').hasMatch(header) &&
              RegExp(r'credit|\bcr\b').hasMatch(header)) ||
          header == 'type' ||
          header == 'transaction type' ||
          header == 'd/c' ||
          header == 'c/d';
      if (_hasAny(header, _balanceWords)) {
        kinds[index] = _ColumnKind.balance;
      } else if (_hasAny(header, _dateWords) && !_hasAny(header, ['update'])) {
        kinds[index] = _hasAny(header, _valueDateWords)
            ? _ColumnKind.valueDate
            : _ColumnKind.date;
      } else if (isDebitCredit) {
        kinds[index] = _ColumnKind.directionFlag;
      } else if (!_identifierHeader.hasMatch(header) &&
          (_hasAny(header, _outflowWords) || _outflowExact.contains(header))) {
        kinds[index] = _ColumnKind.outflow;
      } else if (!_identifierHeader.hasMatch(header) &&
          (_hasAny(header, _inflowWords) || _inflowExact.contains(header))) {
        kinds[index] = _ColumnKind.inflow;
      } else if (!_identifierHeader.hasMatch(header) &&
          _hasAny(header, _signedWords)) {
        kinds[index] = _ColumnKind.signed;
      } else if (!_identifierHeader.hasMatch(header) ||
          _hasAny(header, _descriptionHigh)) {
        final rank = _hasAny(header, _descriptionHigh)
            ? 2
            : (_hasAny(header, _descriptionLow) ? 1 : 0);
        if (rank > descriptionRank) {
          description = index;
          descriptionRank = rank;
        }
      }
    }
    final hasDate = kinds.values.any(
      (kind) => kind == _ColumnKind.date || kind == _ColumnKind.valueDate,
    );
    final hasAmount = kinds.values.any(
      (kind) =>
          kind == _ColumnKind.outflow ||
          kind == _ColumnKind.inflow ||
          kind == _ColumnKind.signed,
    );
    if (!hasDate || !hasAmount) return null;
    if (description >= 0) kinds[description] = _ColumnKind.description;
    return _SheetColumns._(kinds, description);
  }

  List<int> _columns(_ColumnKind kind) => [
    for (final entry in kinds.entries)
      if (entry.value == kind) entry.key,
  ];

  List<int> get amountColumns => [
    ..._columns(_ColumnKind.outflow),
    ..._columns(_ColumnKind.inflow),
    ..._columns(_ColumnKind.signed),
  ];

  _RawRow? read(
    List<String> row,
    NumberStyle style,
    bool Function(String) looksLikeDescription,
  ) {
    String cell(int index) => index < row.length ? row[index].trim() : '';

    DateHit? date;
    for (final index in [
      ..._columns(_ColumnKind.date),
      ..._columns(_ColumnKind.valueDate),
    ]) {
      date = StatementDates.parseCell(cell(index));
      if (date != null) break;
    }
    if (date == null) return null;

    AmountToken? first(int index) {
      for (final token in AmountScanner.scan(cell(index), style)) {
        if (token.value > 0 && token.digitCount <= 12) return token;
      }
      return null;
    }

    AmountToken? amount;
    bool? credit;
    for (final index in _columns(_ColumnKind.outflow)) {
      amount = first(index);
      if (amount != null) {
        credit = false;
        break;
      }
    }
    if (amount == null) {
      for (final index in _columns(_ColumnKind.inflow)) {
        amount = first(index);
        if (amount != null) {
          credit = true;
          break;
        }
      }
    }
    if (amount == null) {
      for (final index in _columns(_ColumnKind.signed)) {
        amount = first(index);
        if (amount != null) break;
      }
      if (amount != null) {
        if (amount.creditMarker) credit = true;
        if (amount.debitMarker) credit = false;
      }
    }
    if (amount == null) return null;

    for (final index in _columns(_ColumnKind.directionFlag)) {
      final flag = cell(index).toLowerCase();
      if (RegExp(r'^(?:cr|c|credit|haben|h|deposit|return|refund|payment)$')
          .hasMatch(flag)) {
        credit = true;
      } else if (RegExp(r'^(?:dr|d|debit|soll|s|withdrawal|sale|purchase)$')
          .hasMatch(flag)) {
        credit = false;
      }
    }

    var description = descriptionColumn >= 0 ? cell(descriptionColumn) : '';
    if (!looksLikeDescription(description)) {
      description = '';
      for (var index = 0; index < row.length; index++) {
        if (kinds.containsKey(index)) continue;
        if (looksLikeDescription(cell(index))) {
          description = cell(index);
          break;
        }
      }
    }
    if (description.isEmpty) return null;

    final balanceColumns = _columns(_ColumnKind.balance);
    final balanceToken = balanceColumns.isEmpty
        ? null
        : AmountScanner.scan(cell(balanceColumns.first), style).firstOrNull;
    return _RawRow(
      date: date,
      description: description,
      amount: amount.value,
      negative: amount.isNegative,
      credit: credit,
      balance: balanceToken == null
          ? null
          : balanceToken.value * (balanceToken.isNegative ? -1 : 1),
    );
  }
}
