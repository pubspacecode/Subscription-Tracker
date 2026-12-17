import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../../settings/data/currency_provider.dart';
import '../data/service_repository.dart';
import 'photo_import_analyzer.dart';
import 'photo_text.dart';
import 'statement_parser_service.dart';

export 'photo_import_analyzer.dart'
    show PhotoImportResult, PhotoImportKind, PhotoSubscriptionDetails;

final subscriptionParserServiceProvider = Provider<SubscriptionParserService>((
  ref,
) {
  return SubscriptionParserService(
    ref.read(serviceRepositoryProvider),
    ref.read(statementParserServiceProvider),
  );
});

/// Reads subscriptions from photos, screenshots and camera scans, entirely on
/// the device.
class SubscriptionParserService {
  SubscriptionParserService(this._serviceRepository, this._statementParser);

  static const _channel = MethodChannel(
    'com.mb.pm.subscriptiontracker/document_intelligence',
  );

  final ServiceRepository _serviceRepository;
  final StatementParserService _statementParser;

  /// Opens the iPhone document camera (edge detection, straightening,
  /// several pages). Returns image paths, empty when cancelled, or null when
  /// this device has no document camera.
  static Future<List<String>?> scanWithDocumentCamera() async {
    if (!Platform.isIOS) return null;
    try {
      final paths = await _channel.invokeListMethod<String>('scanDocument');
      return paths ?? const [];
    } on PlatformException catch (error) {
      if (error.code == 'unsupported') return null;
      rethrow;
    } on MissingPluginException {
      return null;
    }
  }

  Future<PhotoImportResult> parseImages(
    List<String> imagePaths, {
    required String preferredCurrency,
  }) async {
    final pages = <OcrPage>[];
    for (final path in imagePaths.take(20)) {
      pages.add(await _read(path));
    }
    return PhotoImportAnalyzer(
      statementParser: _statementParser,
      services: _serviceRepository.getAllServices(),
      preferredCurrency: preferredCurrency,
      supportedCurrencies: {
        for (final currency in supportedCurrencies) currency.code,
      },
    ).analyze(pages);
  }

  /// Apple Vision on iPhone (all the device's languages, plus tables on
  /// iOS 26); ML Kit elsewhere or if Vision is unavailable.
  Future<OcrPage> _read(String path) async {
    if (Platform.isIOS) {
      try {
        final response = await _channel.invokeMapMethod<String, dynamic>(
          'recognizeImageText',
          {'path': path},
        );
        final lines = [
          for (final raw in (response?['lines'] as List? ?? const []))
            if (raw is Map)
              OcrLine(
                text: raw['text'] as String? ?? '',
                left: (raw['left'] as num? ?? 0).toDouble(),
                top: (raw['top'] as num? ?? 0).toDouble(),
                width: (raw['width'] as num? ?? 0).toDouble(),
                height: (raw['height'] as num? ?? 0).toDouble(),
                angle: (raw['angle'] as num? ?? 0).toDouble(),
              ),
        ];
        final tables = [
          for (final table in (response?['tables'] as List? ?? const []))
            if (table is List)
              [
                for (final row in table)
                  if (row is List) [for (final cell in row) '$cell'],
              ],
        ];
        if (lines.isNotEmpty || tables.isNotEmpty) {
          return OcrPage(lines: lines, tables: tables);
        }
      } on PlatformException catch (error) {
        debugPrint('Vision text recognition unavailable: ${error.code}');
      } on MissingPluginException {
        // Fall through to ML Kit.
      }
    }
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final recognized = await recognizer.processImage(
        InputImage.fromFilePath(path),
      );
      return OcrPage(
        lines: [
          for (final block in recognized.blocks)
            for (final line in block.lines)
              OcrLine(
                text: line.text,
                left: line.boundingBox.left,
                top: line.boundingBox.top,
                width: line.boundingBox.width,
                height: line.boundingBox.height,
                angle: _slope(line),
              ),
        ],
      );
    } finally {
      await recognizer.close();
    }
  }

  static double _slope(TextLine line) {
    final corners = line.cornerPoints;
    if (corners.length < 2) return (line.angle ?? 0) * math.pi / 180;
    final topLeft = corners[0];
    final topRight = corners[1];
    return math.atan2(
      (topRight.y - topLeft.y).toDouble(),
      (topRight.x - topLeft.x).toDouble(),
    );
  }
}
