import '../../../../core/presentation/legal_screen.dart';
import '../../../../core/presentation/widgets/ios_status_dialog.dart';
import '../../paywall/data/premium_service.dart';
import '../../../../core/presentation/premium_feature_gate.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../core/presentation/widgets/bounceable.dart';
import '../../settings/data/currency_provider.dart';
import '../../../core/markets/supported_market.dart';
import '../../../core/database/hive_service.dart';
import 'icloud_backup_screen.dart';
import '../data/notification_settings_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  SupportedMarket? _selectedMarket;

  @override
  void initState() {
    super.initState();
    _selectedMarket = SupportedMarket.byCode(
      HiveService.settingsBox.get('selected_market_code_v1') as String?,
    );
  }

  Future<void> _restorePurchases(BuildContext context) async {
    await presentIosProcessingDialog(
      context,
      title: 'Restoring purchases',
      message: 'Checking your App Store account…',
    );
    final premium = PremiumService();
    try {
      await premium.restorePurchases();
    } finally {
      if (context.mounted) dismissIosProcessingDialog(context);
    }
    if (!context.mounted) return;
    final error = premium.error;
    await showIosMessageDialog(
      context,
      title: error == null ? 'Purchase restore complete' : 'Unable to restore',
      message:
          error ??
          premium.message ??
          'The App Store restore request completed.',
    );
  }

  Future<void> _openExternal(BuildContext context, Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Present a consistent in-app error below.
    }
    if (context.mounted) {
      await showIosMessageDialog(
        context,
        title: 'Unable to open link',
        message: 'Please check your internet connection and try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedCurrency = ref.watch(currencyProvider);
    final selectedMarket = _selectedMarket;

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
                icon: Icons.public,
                title: 'Service suggestions',
                subtitle: selectedMarket?.name ?? 'Choose services',
                showArrow: true,
                onTap: () => _showMarketDialog(context, selectedMarket),
              ),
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
                      await showAppFeedback(
                        context,
                        'Email airsharetech@gmail.com for support.',
                        title: 'Unable to open email',
                      );
                    }
                  } catch (_) {
                    if (context.mounted) {
                      await showAppFeedback(
                        context,
                        'Email airsharetech@gmail.com for support.',
                        title: 'Unable to open email',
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
                  SharePlus.instance.share(
                    ShareParams(
                      text:
                          'Check out Subscription Tracker! It helps me manage all my recurring expenses.',
                      sharePositionOrigin: box == null
                          ? const Rect.fromLTWH(0, 0, 1, 1)
                          : box.localToGlobal(Offset.zero) & box.size,
                    ),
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
                  subtitle: 'Back up and restore your app data',
                  showArrow: true,
                  isLast: true,
                  trailing: ListenableBuilder(
                    listenable: PremiumService(),
                    builder: (context, _) => PremiumAccess.isPremium
                        ? const SizedBox.shrink()
                        : premiumLockIcon(size: 15),
                  ),
                  onTap: () async {
                    if (!await PremiumAccess.require(context) ||
                        !context.mounted)
                      return;
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ICloudBackupScreen(),
                      ),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 24),
          const _SettingsSectionHeader(title: 'PREMIUM & PURCHASES'),
          _SettingsSection(
            children: [
              _SettingsTile(
                icon: Icons.workspace_premium_rounded,
                iconColor: const Color(0xFFD5B5FF),
                title: 'Upgrade to Premium',
                subtitle: 'Unlock unlimited active subscriptions',
                showArrow: true,
                onTap: () => context.push('/paywall'),
              ),
              _SettingsTile(
                icon: Icons.restore_rounded,
                iconColor: const Color(0xFF64D2FF),
                title: 'Restore purchases',
                subtitle: 'Recover a previous App Store purchase',
                showArrow: true,
                onTap: () => _restorePurchases(context),
              ),
              _SettingsTile(
                icon: Icons.manage_accounts_rounded,
                iconColor: const Color(0xFF63E6A5),
                title: 'Manage subscription',
                subtitle: 'Change or cancel through the App Store',
                showExternalArrow: true,
                isLast: true,
                onTap: () => _openExternal(context, LegalContent.management),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const _SettingsSectionHeader(title: 'ABOUT & LEGAL'),
          _SettingsSection(
            children: [
              _SettingsTile(
                icon: Icons.privacy_tip_outlined,
                title: 'Privacy Policy',
                showArrow: true,
                onTap: () => _openExternal(context, LegalContent.privacyUrl),
              ),
              _SettingsTile(
                icon: Icons.description_outlined,
                title: 'Terms of Use',
                showArrow: true,
                onTap: () => _openExternal(context, LegalContent.termsUrl),
              ),
              if (Platform.isIOS)
                _SettingsTile(
                  icon: Icons.apple,
                  title: 'Apple Standard EULA',
                  showExternalArrow: true,
                  onTap: () => _openExternal(
                    context,
                    Uri.parse(
                      'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/',
                    ),
                  ),
                ),
              _SettingsTile(
                icon: Icons.currency_exchange_rounded,
                title: 'Exchange-rate information',
                subtitle: 'Daily estimates provided by ExchangeRate-API',
                showExternalArrow: true,
                onTap: () => _openExternal(
                  context,
                  Uri.parse('https://www.exchangerate-api.com'),
                ),
              ),
              _SettingsTile(
                icon: Icons.code_rounded,
                title: 'Open-source licenses',
                showArrow: true,
                isLast: true,
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Subscription Tracker',
                ),
              ),
            ],
          ),
          const SizedBox(height: 40),
          // Bottom Navigation Bar Placeholder is handled by the main shell
        ],
      ),
    );
  }

  Future<void> _showMarketDialog(
    BuildContext context,
    SupportedMarket? current,
  ) async {
    final selected = await showModalBottomSheet<SupportedMarket>(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .72,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  'Service suggestions',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: SupportedMarket.selectionOptions.length,
                  itemBuilder: (context, index) {
                    final market = SupportedMarket.selectionOptions[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 8,
                      ),
                      minVerticalPadding: 10,
                      title: Text(
                        market.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFF4F2FA),
                        ),
                      ),
                      subtitle: Text(
                        market.code == SupportedMarket.other.code
                            ? 'Browse providers from all included countries'
                            : 'Focus suggestions on ${market.name} and global providers',
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.3,
                          color: Color(0xFFAAA7B4),
                        ),
                      ),
                      trailing: market.code == current?.code
                          ? const Icon(
                              Icons.check_circle,
                              color: Color(0xFF9C91FF),
                            )
                          : null,
                      onTap: () => Navigator.of(context).pop(market),
                    );
                  },
                  separatorBuilder: (context, index) => const Divider(
                    height: 1,
                    indent: 24,
                    endIndent: 24,
                    color: Color(0xFF34323B),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || !context.mounted) return;
    try {
      await HiveService.settingsBox.put(
        'selected_market_code_v1',
        selected.code,
      );
      await HiveService.settingsBox.put(
        'country_selection_source_v1',
        'user_confirmed',
      );
      if (mounted) {
        setState(() => _selectedMarket = selected);
      }
      await HiveService.initializeCatalog(selected.code);
    } catch (_) {
      if (context.mounted) {
        await showIosMessageDialog(
          context,
          title: 'Could not change region',
          message: 'The service list could not be updated. Please try again.',
        );
      }
    }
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
                            color: Colors.white.withValues(alpha: 0.3),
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
                                color: Colors.white.withValues(alpha: 0.4),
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

class _SettingsSectionHeader extends StatelessWidget {
  const _SettingsSectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 12, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          color: Color(0xFF8E8E93),
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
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
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool showArrow;
  final bool showExternalArrow;
  final bool isLast;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    this.iconColor,
    required this.title,
    this.subtitle,
    this.trailing,
    this.showArrow = false,
    this.showExternalArrow = false,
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
            padding: EdgeInsets.symmetric(
              horizontal: 16,
              vertical: subtitle == null ? 15 : 13,
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: (iconColor ?? Colors.white).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, color: iconColor ?? Colors.white, size: 20),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle!,
                          style: const TextStyle(
                            color: Color(0xFF8E8E93),
                            fontSize: 12.5,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[trailing!, const SizedBox(width: 8)],
                if (showArrow)
                  const Icon(
                    Icons.chevron_right,
                    color: Color(0xFF8E8E93),
                    size: 20,
                  ),
                if (showExternalArrow)
                  const Icon(
                    Icons.open_in_new_rounded,
                    color: Color(0xFF8E8E93),
                    size: 17,
                  ),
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
