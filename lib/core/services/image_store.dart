import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

abstract final class ImageStore {
  static Future<String?> persist(String? path) async {
    if (path == null) return null;
    final dir = Directory(
      '${(await getApplicationDocumentsDirectory()).path}/subscription_images',
    );
    await dir.create(recursive: true);
    if (path.startsWith('${dir.path}/') && await File(path).exists()) {
      return path;
    }
    final source = File(path);
    if (!await source.exists()) return null;
    final extension = path.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    return (await source.copy(
      '${dir.path}/${const Uuid().v4()}.$extension',
    )).path;
  }
}
