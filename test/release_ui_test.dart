import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:subscription_tracker/core/database/hive_service.dart';
import 'package:subscription_tracker/core/constants/theme.dart';
import 'package:subscription_tracker/core/presentation/legal_screen.dart';
import 'package:subscription_tracker/features/paywall/presentation/paywall_screen.dart';

class UnavailableStore extends InAppPurchasePlatform {
  @override
  Future<bool> isAvailable() async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUpAll(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    InAppPurchase.instance;
    InAppPurchasePlatform.instance = UnavailableStore();
    debugDefaultTargetPlatformOverride = null;
    dir = await Directory.systemTemp.createTemp('ui_release_');
    Hive.init(dir.path);
    await Hive.openBox(HiveService.settingsBoxName);
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'paywall scrolls on a small phone at text scale $scale without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(320, 568),
                textScaler: TextScaler.linear(scale),
              ),
              child: const PaywallScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), null);
        expect(find.text('Subscription Tracker Premium'), findsNothing);
        expect(find.text('Usage reminder'), findsOneWidget);
        expect(find.text('Multi-currency support'), findsOneWidget);
        expect(find.text('Single receipt import'), findsOneWidget);
        expect(find.text('Renewal reminder'), findsOneWidget);
        expect(find.text('Multi-subscription import'), findsOneWidget);
        expect(find.text('Custom subscription'), findsOneWidget);
        expect(find.text('iCloud backup'), findsOneWidget);
        expect(find.text('Analytics & spending'), findsOneWidget);
        expect(find.text('CSV / PDF export'), findsOneWidget);
        expect(find.text('Up to 3'), findsOneWidget);
        expect(find.text('Unlimited'), findsOneWidget);
        expect(find.byIcon(Icons.cancel_rounded), findsNWidgets(6));
        expect(find.byIcon(Icons.check_circle), findsNWidgets(16));
        expect(find.text('Start 7-Day Free Trial'), findsNothing);
        expect(tester.takeException(), null);
      },
    );
  }
  testWidgets('privacy disclosures include cloud copies, SDKs and deletion', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: LegalScreen(privacy: true)),
    );
    expect(find.textContaining('ML Kit'), findsOneWidget);
    expect(
      find.textContaining('Local deletion does not remove'),
      findsOneWidget,
    );
    expect(tester.takeException(), null);
  });
}
