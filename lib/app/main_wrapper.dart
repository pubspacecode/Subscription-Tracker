import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/presentation/premium_feature_gate.dart';
import '../features/paywall/data/premium_service.dart';

class MainWrapper extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const MainWrapper({super.key, required this.navigationShell});

  Future<void> _goBranch(int index, BuildContext context) async {
    if (index == 2 && !await PremiumAccess.require(context)) return;
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: navigationShell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        navigationShell.goBranch(0);
      },
      child: Scaffold(
        body: navigationShell,
        bottomNavigationBar: ListenableBuilder(
          listenable: PremiumService(),
          builder: (context, _) => NavigationBar(
            backgroundColor: Colors.black,
            elevation: 0,
            selectedIndex: navigationShell.currentIndex,
            onDestinationSelected: (index) => _goBranch(index, context),
            destinations: [
              NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard),
                label: 'Subs',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month),
                label: 'Calendar',
              ),
              NavigationDestination(
                icon: _analyticsIcon(Icons.analytics_outlined),
                selectedIcon: _analyticsIcon(Icons.analytics),
                label: 'Analytics',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: 'Settings',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _analyticsIcon(IconData icon) => Stack(
    clipBehavior: Clip.none,
    children: [
      Icon(icon),
      if (!PremiumAccess.isPremium)
        Positioned(right: -8, top: -5, child: premiumLockIcon(size: 11)),
    ],
  );
}
