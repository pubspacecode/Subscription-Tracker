import 'package:path_provider/path_provider.dart';
import '../data/currency_provider.dart';
import '../data/notification_settings_provider.dart';
import '../data/exchange_rate_provider.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/database/hive_service.dart';
import '../../../../core/services/export_service.dart';
import '../../../../core/notifications/notification_service.dart';
import '../../../../core/presentation/widgets/ios_status_dialog.dart';
import '../../../../core/presentation/premium_feature_gate.dart';
import '../../paywall/data/premium_service.dart';

class DataSettingsScreen extends ConsumerStatefulWidget {
  const DataSettingsScreen({super.key});

  @override
  ConsumerState<DataSettingsScreen> createState() => _DataSettingsScreenState();
}

class _DataSettingsScreenState extends ConsumerState<DataSettingsScreen> {
  bool _isExporting = false;

  Rect _origin() {
    final box = context.findRenderObject() as RenderBox?;
    return box == null
        ? const Rect.fromLTWH(0, 0, 1, 1)
        : box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _handleExport(
    Future<void> Function() exportFn,
    String label,
  ) async {
    if (!await PremiumAccess.require(context)) return;
    if (_isExporting) return;

    setState(() => _isExporting = true);
    try {
      await exportFn();
    } catch (e) {
      if (mounted) {
        await showAppFeedback(
          context,
          'Error exporting $label: $e',
          title: 'Export failed',
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        title: const Text(
          'Data',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
          onPressed: () => context.pop(),
        ),
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              // ── Export section ─────────────────────────────────────────────
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF1C1C1E),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(
                        Icons.file_download,
                        color: Colors.blue,
                      ),
                      title: const Text(
                        'Export as CSV',
                        style: TextStyle(color: Colors.white),
                      ),
                      trailing: ListenableBuilder(
                        listenable: PremiumService(),
                        builder: (context, _) => PremiumAccess.isPremium
                            ? const SizedBox.shrink()
                            : premiumLockIcon(size: 15),
                      ),
                      onTap: () => _handleExport(
                        () => ExportService().exportToCSV(
                          sharePositionOrigin: _origin(),
                        ),
                        'CSV',
                      ),
                    ),
                    const Divider(
                      height: 1,
                      color: Color(0xFF2C2C2E),
                      indent: 56,
                    ),
                    ListTile(
                      leading: const Icon(
                        Icons.picture_as_pdf,
                        color: Colors.red,
                      ),
                      title: const Text(
                        'Export as PDF',
                        style: TextStyle(color: Colors.white),
                      ),
                      trailing: ListenableBuilder(
                        listenable: PremiumService(),
                        builder: (context, _) => PremiumAccess.isPremium
                            ? const SizedBox.shrink()
                            : premiumLockIcon(size: 15),
                      ),
                      onTap: () => _handleExport(
                        () => ExportService().exportToPDF(
                          sharePositionOrigin: _origin(),
                        ),
                        'PDF',
                      ),
                    ),
                  ],
                ),
              ),

              // ── Delete all ─────────────────────────────────────────────────
              const SizedBox(height: 24),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF1C1C1E),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: ListTile(
                  leading: const Icon(Icons.delete_forever, color: Colors.red),
                  title: const Text(
                    'Delete Local Data',
                    style: TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onTap: () => _showDeleteConfirmation(context),
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Deletes local records, images and preferences. Existing iCloud backups and files you shared elsewhere remain. Paid subscriptions are not cancelled.',
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
          if (_isExporting)
            Container(
              color: Colors.black54,
              child: const Center(
                child: CircularProgressIndicator(color: Color(0xFF6C63FF)),
              ),
            ),
        ],
      ),
    );
  }

  void _showDeleteConfirmation(BuildContext context) {
    showAppConfirmationDialog(
      context,
      title: 'Delete Local Data?',
      message:
          'Delete local records and preferences? This cannot be undone. To remove cloud copies, delete Subscription Tracker Backup in iCloud Drive. Store purchase access is retained.',
      confirmLabel: 'Delete',
      destructive: true,
    ).then((confirmed) async {
      if (confirmed != true) return;
      await HiveService.subscriptionBox.clear();
      await HiveService.listsBox.clear();
      await HiveService.categoriesBox.clear();
      await HiveService.paymentMethodsBox.clear();
      await HiveService.spendHistoryBox.clear();
      final billing = {
        for (final key in [
          'verified_premium_entitlement',
          'premium_purchase_evidence',
        ])
          if (HiveService.settingsBox.containsKey(key))
            key: HiveService.settingsBox.get(key),
      };
      await HiveService.settingsBox.clear();
      await HiveService.settingsBox.putAll(billing);
      await NotificationService().rescheduleAll([]);
      final documents = await getApplicationDocumentsDirectory();
      final images = Directory('${documents.path}/subscription_images');
      if (await images.exists()) await images.delete(recursive: true);
      final temporary = await getTemporaryDirectory();
      await for (final entry in temporary.list()) {
        await entry.delete(recursive: true);
      }
      ref.invalidate(currencyProvider);
      ref.invalidate(notificationSettingsProvider);
      ref.invalidate(exchangeRateProvider);
      if (context.mounted) {
        await showAppFeedback(context, 'Local records and preferences deleted');
      }
    });
  }
}
