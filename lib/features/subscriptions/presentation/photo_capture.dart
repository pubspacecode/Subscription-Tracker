import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:image_picker/image_picker.dart';

import '../application/subscription_parser_service.dart';

/// Lets the person scan pages with the camera or choose photos and
/// screenshots, then returns the image paths to read.
abstract final class PhotoCapture {
  static const _maxImages = 10;

  static Future<List<String>> pick(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.document_scanner_outlined,
                color: Colors.white,
              ),
              title: const Text(
                'Scan with camera',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: const Text(
                'Receipts, bills or statement pages. Several pages at once.',
                style: TextStyle(color: Color(0xFF98989D)),
              ),
              onTap: () => Navigator.pop(sheet, 'scan'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Colors.white),
              title: const Text(
                'Choose photos or screenshots',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: const Text(
                'App Store, Google Play or bank app screenshots, up to 10.',
                style: TextStyle(color: Color(0xFF98989D)),
              ),
              onTap: () => Navigator.pop(sheet, 'gallery'),
            ),
          ],
        ),
      ),
    );
    if (choice == null) return const [];
    if (choice == 'gallery') {
      final images = await ImagePicker().pickMultiImage(limit: _maxImages);
      return images.map((image) => image.path).take(_maxImages).toList();
    }
    return _scan();
  }

  static Future<List<String>> _scan() async {
    if (Platform.isIOS) {
      final scanned = await SubscriptionParserService.scanWithDocumentCamera();
      if (scanned != null) return scanned;
      // No document camera on this device: take a single photo instead.
      final photo = await ImagePicker().pickImage(source: ImageSource.camera);
      return photo == null ? const [] : [photo.path];
    }
    final scanner = DocumentScanner(
      options: DocumentScannerOptions(
        mode: ScannerMode.filter,
        pageLimit: _maxImages,
        isGalleryImport: true,
      ),
    );
    try {
      final result = await scanner.scanDocument();
      return result.images ?? const [];
    } finally {
      await scanner.close();
    }
  }
}
