import 'backup_store.dart';
import 'dart:convert';
import 'dart:io';
import 'package:icloud_storage/icloud_storage.dart';
import 'package:path_provider/path_provider.dart';

/// The iCloud container registered in the Apple Developer Portal and Xcode.
const _containerId = 'iCloud.com.mb.pm.subscriptiontracker';

/// The filename stored in the iCloud Documents container.
const _backupFileName = 'subscriptions_backup.json';

class ICloudBackupService {
  static final ICloudBackupService _instance = ICloudBackupService._internal();
  factory ICloudBackupService() => _instance;
  ICloudBackupService._internal();

  // ─── Backup ─────────────────────────────────────────────────────────────────

  /// Serialises all Hive data to JSON and uploads it to iCloud.
  /// Returns the [DateTime] of the backup on success.
  Future<DateTime> backup({void Function(double progress)? onProgress}) async {
    final payload = jsonEncode(await BackupStore.snapshot());
    if (payload.length > 100 * 1024 * 1024) {
      throw const FormatException(
        'Backup exceeds 100 MB. Remove oversized images and try again.',
      );
    }

    // Write to temp file
    final dir = await getTemporaryDirectory();
    final tmpFile = File('${dir.path}/$_backupFileName');
    await tmpFile.writeAsString(payload, flush: true);

    try {
      // Upload to iCloud
      await ICloudStorage.upload(
        containerId: _containerId,
        filePath: tmpFile.path,
        destinationRelativePath: _backupFileName,
        onProgress: onProgress != null
            ? (stream) => stream.listen((progress) => onProgress(progress))
            : null,
      );

      return DateTime.now();
    } finally {
      if (await tmpFile.exists()) await tmpFile.delete();
    }
  }

  // ─── Restore ────────────────────────────────────────────────────────────────

  /// Downloads the backup from iCloud and re-imports all data into Hive.
  Future<void> restore({void Function(double progress)? onProgress}) async {
    final dir = await getTemporaryDirectory();
    final localPath = '${dir.path}/$_backupFileName';

    try {
      await ICloudStorage.download(
        containerId: _containerId,
        relativePath: _backupFileName,
        destinationFilePath: localPath,
        onProgress: onProgress != null
            ? (stream) => stream.listen((progress) => onProgress(progress))
            : null,
      );

      final file = File(localPath);
      if (!await file.exists()) {
        throw Exception('Restore failed: no backup found in iCloud.');
      }

      if (await file.length() > 100 * 1024 * 1024) {
        throw const FormatException('Backup exceeds the supported size.');
      }
      final raw = jsonDecode(await file.readAsString()) as Map<String, dynamic>;

      await BackupStore.restore(raw);
    } finally {
      final tmp = File(localPath);
      if (await tmp.exists()) await tmp.delete();
    }
  }

  // ─── Metadata ───────────────────────────────────────────────────────────────

  /// Returns the date of the last backup, or null if none exists.
  Future<DateTime?> lastBackupDate() async {
    try {
      final files = await ICloudStorage.gather(
        containerId: _containerId,
        onUpdate: null,
      );
      final match = files.where((f) => f.relativePath == _backupFileName);
      if (match.isEmpty) return null;
      return match.first.contentChangeDate;
    } catch (_) {
      return null;
    }
  }

  /// Whether iCloud is available on this device (signed in, Drive enabled).
  static Future<bool> isAvailable() async {
    if (!Platform.isIOS && !Platform.isMacOS) return false;
    try {
      await ICloudStorage.gather(containerId: _containerId, onUpdate: null);
      return true;
    } catch (_) {
      return false;
    }
  }
}
