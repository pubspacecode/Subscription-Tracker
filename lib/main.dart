import 'core/config/dev_mode.dart';
import 'core/presentation/currency_guard.dart';
import 'features/onboarding/presentation/launch_flow.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:subscription_tracker/features/settings/presentation/settings_screen.dart';
import 'package:subscription_tracker/features/settings/presentation/lists_screen.dart';
import 'package:subscription_tracker/features/settings/presentation/categories_screen.dart';
import 'package:subscription_tracker/features/settings/presentation/notification_settings_screen.dart';
import 'package:subscription_tracker/features/settings/presentation/data_settings_screen.dart';
import 'package:subscription_tracker/features/settings/presentation/payment_methods_screen.dart';
import 'package:subscription_tracker/features/subscriptions/presentation/add_subscription_screen.dart';

import 'app/main_wrapper.dart';
import 'core/constants/theme.dart';
import 'core/presentation/animations/smooth_transitions.dart';
import 'core/database/hive_service.dart';
import 'core/notifications/notification_service.dart';
import 'features/calendar/presentation/calendar_screen.dart';
import 'features/subscriptions/presentation/home_screen.dart';
import 'features/subscriptions/presentation/subscription_selection_screen.dart';
import 'features/analytics/presentation/analytics_screen.dart';
import 'core/presentation/premium_feature_gate.dart';

import 'features/subscriptions/presentation/subscription_details_screen.dart';
import 'features/subscriptions/data/subscription_model.dart';

import 'features/paywall/presentation/paywall_screen.dart';
import 'features/paywall/data/premium_service.dart';

import 'features/subscriptions/presentation/billing_history_screen.dart';
import 'features/subscriptions/presentation/detected_subscriptions_screen.dart';
import 'features/subscriptions/application/statement_parser_service.dart';
import 'features/subscriptions/presentation/guide_screen.dart';

import 'package:intl/date_symbol_data_local.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  try {
    await HiveService.init();
  } catch (_) {
    runApp(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Your local records could not be opened. Free some device storage and retry. Your data has not been reset.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                  FilledButton(onPressed: main, child: const Text('Retry')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
  runApp(const ProviderScope(child: SubscriptionTrackerApp()));
}

final _rootNavigatorKey = GlobalKey<NavigatorState>();

final _router = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: '/',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return MainWrapper(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => const HomeScreen(),
              routes: [],
            ),
          ],
        ),

        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/calendar',
              builder: (context, state) => const CalendarScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/analytics',
              builder: (context, state) => const PremiumFeatureGate(
                title: 'Analytics & spending',
                description:
                    'See spending trends, renewal insights and your subscription cost breakdown with Premium.',
                child: AnalyticsScreen(),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              builder: (context, state) => const SettingsScreen(),
              routes: [
                GoRoute(
                  path: 'lists',
                  builder: (context, state) => const ListsScreen(),
                ),
                GoRoute(
                  path: 'categories',
                  builder: (context, state) => const CategoriesScreen(),
                ),
                GoRoute(
                  path: 'notifications',
                  builder: (context, state) =>
                      const NotificationSettingsScreen(),
                ),
                GoRoute(
                  path: 'payment_methods',
                  builder: (context, state) => const PaymentMethodsScreen(),
                ),
                GoRoute(
                  path: 'data',
                  builder: (context, state) => const DataSettingsScreen(),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/welcome',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => OnboardingScreen(
        onComplete: () async {
          context.pop();
        },
      ),
    ),
    GoRoute(
      path: '/subscription_details',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final subscription = state.extra as Subscription;
        return SubscriptionDetailsScreen(subscription: subscription);
      },
    ),
    GoRoute(
      path: '/add',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) => AppTransitions.slideUpPage(
        key: state.pageKey,
        child: const SubscriptionSelectionScreen(),
      ),
    ),
    GoRoute(
      path: '/add_subscription',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;

        final initialName = extra?['name'] as String?;
        final initialIconCodePoint = extra?['iconCodePoint'] as int?;
        final initialColorValue = extra?['colorValue'] as int?;
        final initialCategory = extra?['category'] as String?;
        final initialImagePath = extra?['imagePath'] as String?;
        final initialLogoAssetPath = extra?['logoAssetPath'] as String?;
        final initialAmount = extra?['amount'] as String?;
        final initialNextRenewalDate = extra?['nextRenewalDate'] as DateTime?;
        final subscription = extra?['subscription'] as Subscription?;
        final shouldParse = extra?['shouldParse'] as bool? ?? false;
        final scanImagePaths =
            (extra?['imagePaths'] as List?)?.cast<String>() ??
            [if (shouldParse && initialImagePath != null) initialImagePath];
        final isCustomSubscription =
            extra?['isCustomSubscription'] as bool? ??
            (subscription?.isCustom ??
                (extra == null &&
                    subscription == null &&
                    initialImagePath == null &&
                    !shouldParse));

        final addSubscriptionScreen = AddSubscriptionScreen(
          initialName: initialName,
          initialIconCodePoint: initialIconCodePoint,
          initialColorValue: initialColorValue,
          initialCategory: initialCategory,
          subscription: subscription,
          initialAmount: initialAmount,
          initialNextRenewalDate: initialNextRenewalDate,
          initialImagePath: initialImagePath,
          initialLogoAssetPath: initialLogoAssetPath,
          shouldParse: shouldParse,
          scanImagePaths: scanImagePaths,
          isCustomSubscription: isCustomSubscription,
        );

        return AppTransitions.slideUpPage(
          key: state.pageKey,
          child: isCustomSubscription
              ? PremiumFeatureGate(
                  title: 'Custom subscription',
                  description:
                      'Create a subscription that is not in the service catalog with Premium.',
                  child: addSubscriptionScreen,
                )
              : addSubscriptionScreen,
        );
      },
    ),
    GoRoute(
      path: '/paywall',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) => MaterialPage<void>(
        key: state.pageKey,
        fullscreenDialog: true,
        child: const PaywallScreen(),
      ),
    ),
    GoRoute(
      path: '/guide',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) => AppTransitions.slideUpPage(
        key: state.pageKey,
        child: const GuideScreen(),
      ),
    ),
    GoRoute(
      path: '/billing_history',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final subscription = state.extra as Subscription;
        return BillingHistoryScreen(subscription: subscription);
      },
    ),

    GoRoute(
      path: '/detected_subscriptions',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) {
        final import = state.extra as StatementImportResult;
        return AppTransitions.slideUpPage(
          key: state.pageKey,
          child: PremiumFeatureGate(
            title: 'Multi-subscription import',
            description: 'Import multiple subscriptions at once with Premium.',
            promptImmediately: import.subscriptions.length > 1,
            popWhenDeclined: import.subscriptions.length > 1,
            child: DetectedSubscriptionsScreen(
              subscriptions: import.subscriptions,
              isDirectSubscriptionList: import.isDirectSubscriptionList,
              currencyMarkers: import.currencyMarkers,
            ),
          ),
        );
      },
    ),
  ],
);

class SubscriptionTrackerApp extends StatefulWidget {
  const SubscriptionTrackerApp({super.key});
  @override
  State<SubscriptionTrackerApp> createState() => _AppState();
}

class _AppState extends State<SubscriptionTrackerApp>
    with WidgetsBindingObserver {
  bool _launchReady = false;
  bool _lastPremiumState = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService().tappedSubscription.addListener(_notificationTapped);
    _lastPremiumState = PremiumService().isPremium;
    PremiumService().addListener(_premiumChanged);
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    try {
      await NotificationService().init();
      await NotificationService().updateTimeZone();
      await NotificationService().refreshFromStore();
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _notificationTapped(),
      );
    } catch (_) {
      NotificationService().warning.value =
          'Reminders are unavailable. Check notification settings and try again.';
    }
    await PremiumService().init();
    _lastPremiumState = PremiumService().isPremium;
  }

  void _premiumChanged() {
    final current = PremiumService().isPremium;
    if (current == _lastPremiumState) return;
    _lastPremiumState = current;
    unawaited(NotificationService().refreshFromStore());
  }

  void _notificationTapped() {
    final id = NotificationService().tappedSubscription.value;
    if (id == null || !mounted || !_launchReady) return;
    NotificationService().tappedSubscription.value = null;
    final sub = HiveService.subscriptionBox.get(id);
    if (sub != null && !sub.isDeleted) {
      _router.push('/subscription_details', extra: sub);
    } else {
      _router.go('/calendar');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationService().tappedSubscription.removeListener(
      _notificationTapped,
    );
    PremiumService().removeListener(_premiumChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Renewlia',
    theme: AppTheme.darkTheme,
    routerConfig: _router,
    builder: (context, child) => LaunchFlow(
      welcomeCompleted:
          HiveService.settingsBox.get(onboardingCompletedKey) == true,
      countrySelected:
          HiveService.settingsBox.get('selected_market_code_v1') != null,
      saveWelcomeCompletion: () =>
          HiveService.settingsBox.put(onboardingCompletedKey, true),
      saveMarket: (market, currency) async {
        await HiveService.initializeCatalog(market.code);
        await HiveService.settingsBox.put(
          'selected_market_code_v1',
          market.code,
        );
        await HiveService.settingsBox.put(
          'country_selection_source_v1',
          'user_confirmed',
        );
        await HiveService.settingsBox.put(
          'preferred_currency_code',
          currency.code,
        );
      },
      onReady: () {
        _launchReady = true;
        _notificationTapped();
      },
      child: DevMode.wrap(CurrencyGuard(router: _router, child: child!)),
    ),
    debugShowCheckedModeBanner: false,
  );
}
