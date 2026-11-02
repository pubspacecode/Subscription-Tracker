import 'dart:io';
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
import 'package:intl/intl.dart';
import '../data/service_model.dart';
import '../data/subscription_model.dart';
import '../data/service_repository.dart';

final statementParserServiceProvider = Provider<StatementParserService>((ref) {
  return StatementParserService(ref.read(serviceRepositoryProvider));
});

class Transaction {
  final DateTime date;
  final String description;
  final double amount;

  Transaction({
    required this.date,
    required this.description,
    required this.amount,
  });

  @override
  String toString() => '$date - $description - $amount';
}

/// An error that can safely be shown to someone importing a statement.
class StatementImportException implements Exception {
  const StatementImportException(this.message);
  final String message;

  @override
  String toString() => message;
}

class DetectedSubscription {
  final String name;
  final double amount;
  final BillingCycle billingCycle;
  final DateTime nextDate;
  final DateTime lastPaymentDate;
  final int frequencyCount;
  final double confidence; // 0.0 to 1.0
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
    this.iconCodePoint,
    this.colorValue,
  });
}

/// The outcome of an on-device import. Keeping the transaction count lets the
/// UI distinguish a file that could not be read from one that was read but did
/// not contain a recurring charge.
class StatementImportResult {
  const StatementImportResult({
    required this.transactions,
    required this.subscriptions,
    required this.isDirectSubscriptionList,
  });

  final List<Transaction> transactions;
  final List<DetectedSubscription> subscriptions;
  final bool isDirectSubscriptionList;
}

class _SpreadsheetImport {
  const _SpreadsheetImport({
    required this.transactions,
    required this.subscriptions,
  });

  final List<Transaction> transactions;
  final List<DetectedSubscription> subscriptions;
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
        if (extension == 'pdf') {
          transactions = await parsePdfFile(file);
        } else if (extension == 'csv') {
          final rows = _readCsvRows(file.readAsStringSync());
          directSubscriptions = parseSubscriptionListRows(rows);
          transactions = parseSpreadsheetRows(rows);
        } else if (extension == 'xlsx') {
          final import = _parseXlsxImport(await file.readAsBytes());
          transactions = import.transactions;
          directSubscriptions = import.subscriptions;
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
      document?.dispose();
    }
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
              .where((row) => row.any((cell) => _dateRegex.hasMatch(cell)))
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
      final count = _dateRegex.allMatches(content).length;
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

  List<Transaction> parseText(String text) {
    final transactions = <Transaction>[];
    final lines = text.split('\n').where((l) => l.trim().isNotEmpty).toList();

    final dateRegex = _dateRegex;

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i].trim();

      // Most modern statements extract each transaction as one table row, for
      // example: "22/09/2026 NETFLIX.COM 15.99". Handle that form first.
      final dateMatch = dateRegex.firstMatch(line);
      if (dateMatch != null) {
        try {
          DateTime? date = _parseDate(dateMatch.group(0)!);
          if (date == null) continue;

          final sameLine = _transactionFromTableRow(line, dateMatch, date);
          if (sameLine != null) {
            transactions.add(sameLine);
            continue;
          }

          // Older PDFs often extract each table cell onto a separate line:
          // date -> description -> amount. Retain this fallback.
          String description = '';
          double amount = 0.0;
          bool foundAmount = false;
          bool foundDesc = false;

          for (int j = 1; j <= 4 && i + j < lines.length; j++) {
            final nextLine = lines[i + j].trim();
            if (dateRegex.hasMatch(nextLine)) break;

            final parsedAmount = _parseAmount(nextLine);
            if (parsedAmount != null && !foundAmount) {
              amount = parsedAmount;
              foundAmount = true;
              continue;
            }

            if (!foundDesc && _looksLikeDescription(nextLine)) {
              description = nextLine;
              foundDesc = true;
            }
          }

          if (foundAmount && foundDesc && amount > 0) {
            transactions.add(
              Transaction(date: date, description: description, amount: amount),
            );
            // Skip the lines we consumed?
            // Simple approach: don't manually skip, just let loop continue.
            // Risk: 'Date' line might be re-parsed as description for previous? No, we check dateRegex first.
          }
        } catch (_) {}
      }
    }

    return transactions;
  }

  static final RegExp _dateRegex = RegExp(
    r'(\d{1,4}[/-]\d{1,2}[/-]\d{2,4})|(\d{1,2}\s+(?:de\s+)?[a-zA-Z\u00C0-\u00FF]{3,}\s+(?:de\s+)?\d{2,4})|([a-zA-Z\u00C0-\u00FF]{3,}\s+\d{1,2},?\s+\d{2,4})',
    caseSensitive: false,
  );
  static final RegExp _amountTokenRegex = RegExp(
    r'(?<![\d/])(?:\(?\s*[-+−]?\s*(?:INR|USD|EUR|GBP|₹|\$|€|£|¥)?\s*\d{1,3}(?:[,.\s]\d{3})*(?:[,.]\d{2})\s*\)?)(?:\s*(?:CR|DR))?(?![\d/])',
    caseSensitive: false,
  );

  Transaction? _transactionFromTableRow(
    String line,
    RegExpMatch dateMatch,
    DateTime date,
  ) {
    final remainder = line.substring(dateMatch.end);
    final amounts = _amountTokenRegex.allMatches(remainder).toList();
    if (amounts.isEmpty) return null;
    final amount = _parseAmount(amounts.first.group(0)!);
    if (amount == null || amount <= 0) return null;

    var description = remainder.substring(0, amounts.first.start);
    description = description
        .replaceAll(
          RegExp(
            r'\b(?:debit|credit|card|transaction|amount)\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (!_looksLikeDescription(description)) return null;
    return Transaction(date: date, description: description, amount: amount);
  }

  double? _parseAmount(String value) {
    final original = value.trim();
    if (original.isEmpty || _dateRegex.hasMatch(original)) return null;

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
        compact.contains(RegExp(r'[a-zA-Z\u00C0-\u00FF]')) &&
        !_dateRegex.hasMatch(compact);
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
      for (final sheet in workbook.tables.values) {
        final rows = sheet.rows
            .map((row) => row.map(_spreadsheetCellText).toList())
            .toList();
        transactions.addAll(parseSpreadsheetRows(rows));
        subscriptions.addAll(parseSubscriptionListRows(rows));
      }
      return _SpreadsheetImport(
        transactions: _deduplicateTransactions(transactions),
        subscriptions: _deduplicateSubscriptions(subscriptions),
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
  /// are detected rather than assuming an amount column position, so exports
  /// from Excel and Google Sheets can use Date/Description/Amount ordering.
  List<Transaction> parseSpreadsheetRows(Iterable<List<String>> rows) {
    final fields = rows.toList();
    var dateColumn = -1;
    var amountColumns = <int>[];
    var descriptionColumn = -1;
    var headerRow = -1;

    for (
      var rowIndex = 0;
      rowIndex < fields.length && rowIndex < 25;
      rowIndex++
    ) {
      final row = fields[rowIndex];
      for (var column = 0; column < row.length; column++) {
        final cell = row[column].trim().toLowerCase();
        final isDateHeader = ParsingConstants.dateKeywords.any(
          (keyword) => cell.contains(keyword),
        );
        if (isDateHeader) {
          dateColumn = column;
        }
        if (_isAmountHeader(cell)) {
          amountColumns.add(column);
        }
        // "Transaction Date" contains the generic word "transaction", but
        // is a date column, not a description column.
        if (!isDateHeader &&
            ParsingConstants.descriptionKeywords.any(
              (keyword) => cell.contains(keyword),
            )) {
          descriptionColumn = column;
        }
      }
      if (dateColumn >= 0 && amountColumns.isNotEmpty) {
        headerRow = rowIndex;
        break;
      }
    }

    final transactions = <Transaction>[];
    for (var rowIndex = headerRow + 1; rowIndex < fields.length; rowIndex++) {
      final row = fields[rowIndex];
      if (row.every((cell) => cell.trim().isEmpty)) continue;
      final transaction = _transactionFromSpreadsheetRow(
        row,
        dateColumn: dateColumn,
        amountColumns: amountColumns,
        descriptionColumn: descriptionColumn,
      );
      if (transaction != null) transactions.add(transaction);
    }
    return transactions;
  }

  Transaction? _transactionFromSpreadsheetRow(
    List<String> row, {
    required int dateColumn,
    required List<int> amountColumns,
    required int descriptionColumn,
  }) {
    final dateIndex = dateColumn >= 0
        ? dateColumn
        : row.indexWhere((cell) => _parseDate(cell.trim()) != null);
    if (dateIndex < 0 || dateIndex >= row.length) return null;
    final date = _parseDate(row[dateIndex].trim());
    if (date == null) return null;

    final amount = _amountFromRow(row, amountColumns);
    if (amount == null || amount <= 0) return null;

    final descriptionIndex = descriptionColumn >= 0
        ? descriptionColumn
        : row.indexWhere(
            (cell) => _looksLikeDescription(cell) && cell != row[dateIndex],
          );
    if (descriptionIndex < 0 || descriptionIndex >= row.length) return null;
    final description = row[descriptionIndex].trim();
    if (!_looksLikeDescription(description)) return null;
    return Transaction(date: date, description: description, amount: amount);
  }

  bool _isAmountHeader(String header) =>
      ParsingConstants.amountKeywords.any(
        (keyword) => header.contains(keyword),
      ) ||
      RegExp(r'\b(?:debit|withdrawal|charge|paid|outflow)\b').hasMatch(header);

  double? _amountFromRow(List<String> row, List<int> amountColumns) {
    final candidates = amountColumns
        .where((index) => index >= 0 && index < row.length)
        .map((index) => _parseAmount(row[index]))
        .whereType<double>()
        .where((amount) => amount > 0)
        .toList();
    if (candidates.isNotEmpty) return candidates.first;
    // When a table explicitly identifies its amount/debit columns, do not
    // fall through to unrelated numeric cells such as references or balances.
    if (amountColumns.isNotEmpty) return null;
    return row
        .map(_parseAmount)
        .whereType<double>()
        .firstWhere((amount) => amount > 0, orElse: () => 0);
  }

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

  DateTime? _parseDate(String dateStr) {
    DateTime normalizeYear(DateTime date) {
      if (date.year >= 100) return date;
      final fullYear = date.year >= 70 ? 1900 + date.year : 2000 + date.year;
      return DateTime(
        fullYear,
        date.month,
        date.day,
        date.hour,
        date.minute,
        date.second,
        date.millisecond,
        date.microsecond,
      );
    }

    final isoDate = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})(?:T|$)',
    ).firstMatch(dateStr.trim());
    if (isoDate != null) {
      return DateTime(
        int.parse(isoDate.group(1)!),
        int.parse(isoDate.group(2)!),
        int.parse(isoDate.group(3)!),
      );
    }
    // Try multiple formats
    // Added Spanish locale 'es' to support 'Ene', 'Dic' etc.
    final patterns = [
      'dd/MM/yyyy',
      'dd/MM/yy',
      'dd-MM-yyyy',
      'dd-MM-yy',
      'MM/dd/yyyy',
      'MM/dd/yy',
      'yyyy-MM-dd',
      'd MMM yyyy',
      'd MMM yy',
      'd MMMM yyyy', // Full month name
      'd MMMM yy',
      'dd MMM yyyy',
      'dd MMM yy',
      'MMM d, yyyy',
      'MMM d, yy',
      'MMM d yyyy',
      'MMM d yy',
      'MMMM d, yyyy',
      'MMMM d, yy',
    ];

    // Try multiple formats with supported locales
    for (var locale in ParsingConstants.supportedLocales) {
      for (var pattern in patterns) {
        try {
          final format = DateFormat(pattern, locale);
          final d = format.parseStrict(dateStr.trim());
          return normalizeYear(d);
        } catch (e) {
          // continue
        }
      }
    }

    return null;
  }

  List<DetectedSubscription> analyzeRecurrence(List<Transaction> transactions) {
    if (transactions.isEmpty) return [];

    final allServices = _serviceRepository.getAllServices();

    // 1. Group by a merchant key. Bank descriptors often include reference
    // numbers, country codes and payment-provider wording, so exact strings
    // are not reliable identifiers.
    final Map<String, List<Transaction>> groups = {};
    final Map<String, String> displayNames = {};

    for (var tx in transactions) {
      final service = _matchingService(tx.description, allServices);
      final key = service?.name.toLowerCase() ?? _merchantKey(tx.description);
      if (key.isEmpty) continue;
      groups.putIfAbsent(key, () => []).add(tx);
      displayNames.putIfAbsent(
        key,
        () => service?.name ?? _displayMerchant(tx.description),
      );
    }

    final List<DetectedSubscription> candidates = [];

    // 2. Analyze intervals
    groups.forEach((key, txs) {
      if (txs.length < 2) return;

      txs.sort((a, b) => a.date.compareTo(b.date));

      final List<int> intervals = [];
      for (int i = 0; i < txs.length - 1; i++) {
        intervals.add(txs[i + 1].date.difference(txs[i].date).inDays);
      }

      // Calculate average interval and reject inconsistent intervals. A single
      // average can otherwise classify unrelated payments as monthly.
      if (intervals.isEmpty) return;
      double avg = intervals.reduce((a, b) => a + b) / intervals.length;
      final maxDeviation = intervals
          .map((interval) => (interval - avg).abs())
          .reduce((a, b) => a > b ? a : b);

      BillingCycle? cycle;
      if (avg >= 25 && avg <= 35) {
        cycle = BillingCycle.monthly;
      } else if (avg >= 360 && avg <= 370) {
        cycle = BillingCycle.yearly;
      } else if (avg >= 6 && avg <= 8) {
        cycle = BillingCycle.weekly;
      }

      if (cycle != null && maxDeviation <= _allowedIntervalDeviation(cycle)) {
        // Lookup service details for icon
        int? matchedIcon;
        int? matchedColor;

        final service = _matchingService(displayNames[key]!, allServices);
        matchedIcon = service?.iconCodePoint;
        matchedColor = service?.colorValue;

        final amounts = txs.map((tx) => tx.amount).toList();
        final meanAmount = amounts.reduce((a, b) => a + b) / amounts.length;
        final amountDeviation = amounts
            .map((amount) => (amount - meanAmount).abs() / meanAmount)
            .reduce((a, b) => a > b ? a : b);
        final confidence =
            (0.65 +
                    (txs.length >= 3 ? 0.12 : 0) +
                    (service != null ? 0.1 : 0) +
                    (amountDeviation <= 0.15 ? 0.08 : 0) -
                    (maxDeviation > 1 ? 0.08 : 0))
                .clamp(0.5, 0.98)
                .toDouble();

        // It's a recurrence!
        candidates.add(
          DetectedSubscription(
            name: displayNames[key]!,
            amount: txs.last.amount,
            billingCycle: cycle,
            nextDate: _calculateNextDate(txs.last.date, cycle),
            lastPaymentDate: txs.last.date,
            frequencyCount: txs.length,
            confidence: confidence,
            iconCodePoint: matchedIcon,
            colorValue: matchedColor,
          ),
        );
      }
    });

    return candidates;
  }

  double _allowedIntervalDeviation(BillingCycle cycle) => switch (cycle) {
    BillingCycle.weekly => 1.5,
    BillingCycle.monthly => 5,
    BillingCycle.yearly => 14,
  };

  ServiceModel? _matchingService(
    String description, [
    List<ServiceModel>? services,
  ]) {
    final availableServices = services ?? _serviceRepository.getAllServices();
    final source = _merchantKey(description);
    if (source.isEmpty) return null;
    for (final service in availableServices) {
      final serviceKey = _merchantKey(service.name);
      if (source == serviceKey ||
          source.contains(serviceKey) ||
          serviceKey.contains(source)) {
        return service;
      }
    }
    return null;
  }

  String _merchantKey(String description) {
    const ignoredWords = {
      'com',
      'www',
      'payment',
      'payments',
      'purchase',
      'card',
      'debit',
      'credit',
      'transaction',
      'international',
      'online',
      'bill',
      'billing',
      'intl',
      'india',
      'inc',
      'ltd',
      'llc',
      'pvt',
      'the',
      'via',
      'upi',
    };
    final words = description
        .toLowerCase()
        .replaceAll(RegExp(r'\d+'), ' ')
        .replaceAll(RegExp(r'[^a-z\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((word) => word.length > 1 && !ignoredWords.contains(word))
        .take(3);
    return words.join(' ');
  }

  String _displayMerchant(String description) {
    final key = _merchantKey(description);
    if (key.isEmpty) return description.trim();
    return key
        .split(' ')
        .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
        .join(' ');
  }

  DateTime _calculateNextDate(DateTime lastDate, BillingCycle cycle) {
    if (cycle == BillingCycle.monthly) {
      return DateTime(lastDate.year, lastDate.month + 1, lastDate.day);
    } else if (cycle == BillingCycle.yearly) {
      return DateTime(lastDate.year + 1, lastDate.month, lastDate.day);
    } else {
      return lastDate.add(const Duration(days: 7));
    }
  }
}
