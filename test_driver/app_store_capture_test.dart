import 'dart:io';
import 'package:flutter_driver/flutter_driver.dart';
import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final output = Platform.environment['CAPTURE_DIR'] ?? 'build/app_store_capture';
  await Directory(output).create(recursive: true);
  final driver = await FlutterDriver.connect();
  await integrationDriver(
    driver: driver,
    onScreenshot: (name, bytes, [args]) async {
      final file = File('$output/$name.png');
      await file.writeAsBytes(bytes);
      return true;
    },
  );
}
