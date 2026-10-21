import '../../../../core/presentation/legal_screen.dart';
import '../../paywall/data/premium_service.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../core/presentation/widgets/bounceable.dart';
import '../../settings/data/currency_provider.dart';
import 'icloud_backup_screen.dart';
import '../data/notification_settings_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedCurrency = ref.watch(currencyProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // General Section
          const Padding(
            padding: EdgeInsets.only(left: 12, bottom: 8),
            child: Text(
              'GENERAL',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          _SettingsSection(
            children: [
              _SettingsTile(
                icon: Icons.language,
                title: 'Preferred currency',
                trailing: Text(
                  '${selectedCurrency.code} ${selectedCurrency.symbol}',
                  style: const TextStyle(color: Colors.grey, fontSize: 16),
                ),
                showArrow: true,
                onTap: () =>
                    _showCurrencyDialog(context, ref, selectedCurrency),
              ),
              _SettingsTile(
                icon: Icons.list,
                title: 'Lists',
                showArrow: true,
                onTap: () => context.push('/settings/lists'),
              ),
              _SettingsTile(
                icon: Icons.sell, // Tag icon
                title: 'Categories',
                showArrow: true,
                onTap: () => context.push('/settings/categories'),
              ),
              _SettingsTile(
                icon: Icons.credit_card,
                title: 'Payment methods',
                showArrow: true,
                isLast: true,
                onTap: () => context.push('/settings/payment_methods'),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Notifications Section
          const Padding(
            padding: EdgeInsets.only(left: 12, bottom: 8),
            child: Text(
              'NOTIFICATIONS',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          _SettingsSection(
            children: [
              _SettingsTile(
                icon: Icons.notifications,
                title: 'Notifications',
                trailing: Consumer(
                  builder: (context, ref, _) {
                    final settings = ref.watch(notificationSettingsProvider);
                    final isOn =
                        settings.areRenewalNotificationsEnabled ||
                        settings.areUsageNotificationsEnabled;
                    return Text(
                      isOn ? 'On' : 'Off',
                      style: const TextStyle(color: Colors.grey, fontSize: 16),
                    );
                  },
                ),
                showArrow: true,
                isLast: true,
                onTap: () => context.push('/settings/notifications'),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Support Section
          const Padding(
            padding: EdgeInsets.only(left: 12, bottom: 8),
            child: Text(
              'SUPPORT',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          _SettingsSection(
            children: [
              _SettingsTile(
                icon: Icons.auto_awesome_outlined,
                title: 'Welcome tour',
                showArrow: true,
                onTap: () => context.push('/welcome'),
              ),
              _SettingsTile(
                icon: Icons.mail_outline,
                title: 'Write to Support',
                isLast: false,
                onTap: () async {
                  final Uri emailLaunchUri = Uri(
                    scheme: 'mailto',
                    path: 'airsharetech@gmail.com',
                    query: 'subject=Subscription Tracker Support',
                  );
                  try {
                    final opened = await launchUrl(emailLaunchUri);
                    if (!opened && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Email airsharetech@gmail.com for support.',
                          ),
                        ),
                      );
                    }
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Email airsharetech@gmail.com for support.',
                          ),
                        ),
                      );
                    }
                  }
                },
              ),
              _SettingsTile(
                icon: Icons.ios_share,
                title: 'Share with a friend',
                isLast: true,
                onTap: () {
                  final box = context.findRenderObject() as RenderBox?;
                  Share.share(
                    'Check out Subscription Tracker! It helps me manage all my recurring expenses.',
                    sharePositionOrigin: box == null
                        ? const Rect.fromLTWH(0, 0, 1, 1)
                        : box.localToGlobal(Offset.zero) & box.size,
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Data Section
          const Padding(
            padding: EdgeInsets.only(left: 12, bottom: 8),
            child: Text(
              'DATA',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          _SettingsSection(
            children: [
              _SettingsTile(
                icon: Icons.folder,
                title: 'Data',
                showArrow: true,
                isLast: !Platform.isIOS,
                onTap: () => context.push('/settings/data'),
              ),
              if (Platform.isIOS)
                _SettingsTile(
                  icon: Icons.cloud_done_rounded,
                  title: 'iCloud Backup',
                  showArrow: true,
                  isLast: true,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ICloudBackupScreen(),
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 24),
          const LegalLinks(),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('Restore Purchases'),
            onTap: () async {
              await PremiumService().restorePurchases();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      PremiumService().message ??
                          PremiumService().error ??
                          'Restore requested.',
                    ),
                  ),
                );
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.manage_accounts),
            title: const Text('Manage premium subscription'),
            onTap: () => launchUrl(
              LegalContent.management,
              mode: LaunchMode.externalApplication,
            ),
          ),
          ListTile(
            title: const Text('Rates by ExchangeRate-API'),
            subtitle: const Text(
              'Daily estimates; actual merchant charges may differ.',
            ),
            onTap: () => launchUrl(
              Uri.parse('https://www.exchangerate-api.com'),
              mode: LaunchMode.externalApplication,
            ),
          ),
          ListTile(
            title: const Text('Open-source licenses'),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Subscription Tracker',
            ),
          ),
          const SizedBox(height: 40),
          // Bottom Navigation Bar Placeholder is handled by the main shell
        ],
      ),
    );
  }

  void _showCurrencyDialog(
    BuildContext context,
    WidgetRef ref,
    Currency currentCurrency,
  ) {
    showDialog(
      context: context,
      builder: (context) {
        String searchQuery = '';
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final filteredCurrencies = supportedCurrencies.where((c) {
              final query = searchQuery.toLowerCase();
              return c.code.toLowerCase().contains(query) ||
                  c.countryName.toLowerCase().contains(query);
            }).toList();

            return Dialog(
              backgroundColor: const Color(0xFF1C1C1E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              insetPadding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.8,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 20, 20, 10),
                      child: Text(
                        'Select Currency',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: TextField(
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Search currency or country...',
                          hintStyle: TextStyle(
                            color: Colors.white.withOpacity(0.3),
                          ),
                          prefixIcon: const Icon(
                            Icons.search,
                            color: Colors.grey,
                          ),
                          filled: true,
                          fillColor: const Color(0xFF2C2C2E),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 0,
                          ),
                        ),
                        onChanged: (value) {
                          setDialogState(() {
                            searchQuery = value;
                          });
                        },
                      ),
                    ),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: filteredCurrencies.length,
                        separatorBuilder: (ctx, index) =>
                            const Divider(height: 1, color: Color(0xFF2C2C2E)),
                        itemBuilder: (context, index) {
                          final currency = filteredCurrencies[index];
                          final isSelected =
                              currency.code == currentCurrency.code;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 4,
                            ),
                            title: Text(
                              '${currency.code} ${currency.symbol}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              currency.countryName,
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.4),
                                fontSize: 12,
                              ),
                            ),
                            trailing: isSelected
                                ? const Icon(
                                    Icons.check_circle,
                                    color: Colors.purpleAccent,
                                    size: 24,
                                  )
                                : null,
                            onTap: () {
                              ref
                                  .read(currencyProvider.notifier)
                                  .setCurrency(currency);
                              Navigator.pop(context);
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SettingsSection extends StatelessWidget {
  final List<Widget> children;

  const _SettingsSection({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(children: children),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget? trailing;
  final bool showArrow;
  final bool isLast;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    required this.title,
    this.trailing,
    this.showArrow = false,
    this.isLast = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Bounceable(
      onTap: onTap,
      scaleFactor: 0.98,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (trailing != null) ...[trailing!, const SizedBox(width: 8)],
                if (showArrow)
                  const Icon(Icons.chevron_right, color: Colors.grey, size: 20),
              ],
            ),
          ),
          if (!isLast)
            const Divider(
              height: 1,
              color: Color(0xFF2C2C2E),
              indent: 56, // Align with text start
            ),
        ],
      ),
    );
  }
}
