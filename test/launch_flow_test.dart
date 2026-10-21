import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subscription_tracker/core/constants/theme.dart';
import 'package:subscription_tracker/features/onboarding/presentation/launch_flow.dart';

void main() {
  Widget shell(Widget child) =>
      MaterialApp(theme: AppTheme.darkTheme, home: child);

  testWidgets(
    'splash lasts two seconds, first launch saves before opening app',
    (tester) async {
      bool saved = false;
      int ready = 0;
      await tester.pumpWidget(
        shell(
          LaunchFlow(
            completed: false,
            saveCompletion: () async {
              saved = true;
            },
            onReady: () => ready++,
            child: const Scaffold(body: Text('App home')),
          ),
        ),
      );
      expect(find.byType(SplashScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1999));
      expect(find.byType(SplashScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(ready, 0);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Less surprise.\nMore control.'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Get started'), findsOneWidget);
      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();
      expect(saved, isTrue);
      expect(ready, 1);
      expect(find.text('App home'), findsOneWidget);
    },
  );

  testWidgets('returning launch skips onboarding and disposal cancels timer', (
    tester,
  ) async {
    int ready = 0;
    await tester.pumpWidget(
      shell(
        LaunchFlow(
          completed: true,
          saveCompletion: () async =>
              fail('Returning users do not need a write'),
          onReady: () => ready++,
          child: const Text('App home'),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('App home'), findsOneWidget);
    expect(ready, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      shell(
        LaunchFlow(
          completed: false,
          saveCompletion: () async {},
          onReady: () => fail('Disposed'),
          child: const SizedBox(),
        ),
      ),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'skip persists completion; failed save keeps the tour retryable',
    (tester) async {
      bool failSave = true;
      int attempts = 0;
      await tester.pumpWidget(
        shell(
          OnboardingScreen(
            onComplete: () async {
              attempts++;
              if (failSave) throw StateError('Full storage');
            },
          ),
        ),
      );
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not save your welcome preference. Please try again.'),
        findsOneWidget,
      );
      failSave = false;
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(tester.takeException(), isNull);
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets('all slides fit small phones and scroll at text scale $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        shell(
          MediaQuery(
            data: MediaQueryData(
              size: const Size(320, 568),
              textScaler: TextScaler.linear(scale),
            ),
            child: OnboardingScreen(onComplete: () async {}),
          ),
        ),
      );
      for (var index = 0; index < 3; index++) {
        expect(tester.takeException(), isNull);
        expect(find.bySemanticsLabel('Page ${index + 1} of 3'), findsOneWidget);
        if (const bool.fromEnvironment('CAPTURE_ONBOARDING') && scale == 1.0) {
          await expectLater(
            find.byType(OnboardingScreen),
            matchesGoldenFile('../build/qa/onboarding-$index.png'),
          );
        }
        if (index < 2) {
          await tester.tap(find.text('Continue'));
          await tester.pumpAndSettle();
        }
      }
      expect(find.text('Get started'), findsOneWidget);
    });
  }
}
