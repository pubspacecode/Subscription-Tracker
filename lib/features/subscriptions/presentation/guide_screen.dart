import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';

import '../../../../core/presentation/widgets/bounceable.dart';
import '../../../../core/presentation/widgets/ios_status_dialog.dart';
import '../application/statement_parser_service.dart';
import 'guide_detail_screen.dart';
import '../../../../core/presentation/premium_feature_gate.dart';

class GuideScreen extends ConsumerStatefulWidget {
  const GuideScreen({super.key});

  @override
  ConsumerState<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends ConsumerState<GuideScreen> {
  Future<void> _scanDocument() async {
    try {
      if (Platform.isIOS) {
        final source = await showModalBottomSheet<ImageSource>(
          context: context,
          builder: (sheet) => SafeArea(
            child: Wrap(
              children: [
                ListTile(
                  title: const Text('Take a photo'),
                  onTap: () => Navigator.pop(sheet, ImageSource.camera),
                ),
                ListTile(
                  title: const Text('Choose from gallery'),
                  onTap: () => Navigator.pop(sheet, ImageSource.gallery),
                ),
              ],
            ),
          ),
        );
        if (source == null) return;
        final image = await ImagePicker().pickImage(source: source);
        if (image != null && mounted) {
          context.push(
            '/add_subscription',
            extra: {'imagePath': image.path, 'shouldParse': true},
          );
        }
        return;
      }
      final options = DocumentScannerOptions(
        mode: ScannerMode.filter,
        pageLimit: 1,
      );

      final scanner = DocumentScanner(options: options);
      final result = await scanner.scanDocument();
      await scanner.close();

      if (result.images == null || result.images!.isEmpty) return;

      if (mounted) {
        context.push(
          '/add_subscription?t=${DateTime.now().millisecondsSinceEpoch}',
          extra: {'imagePath': result.images!.first, 'shouldParse': true},
        );
      }
    } catch (e) {
      debugPrint('Error scanning: $e');
      if (mounted) {
        await showIosMessageDialog(
          context,
          title: 'Unable to scan document',
          message: '$e',
        );
      }
    }
  }

  Future<void> _importFile() async {
    var processingVisible = false;

    Future<void> closeProcessingDialog() async {
      if (!processingVisible || !mounted) return;
      dismissIosProcessingDialog(context);
      processingVisible = false;
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }

    try {
      final import = await ref
          .read(statementParserServiceProvider)
          .pickAndParseFile(
            onFileSelected: () async {
              if (!mounted) return;
              processingVisible = true;
              await presentIosProcessingDialog(context);
            },
          );

      await closeProcessingDialog();
      if (mounted && import != null) {
        if (import.subscriptions.isNotEmpty) {
          context.push('/detected_subscriptions', extra: import);
        } else {
          await showIosMessageDialog(
            context,
            title: 'No subscriptions found',
            message: import.transactions.isEmpty
                ? 'No transaction rows could be identified.'
                : '${import.transactions.length} transactions were read, but no recurring schedule was found.',
          );
        }
      }
    } catch (e) {
      debugPrint('Error importing file: $e');
      await closeProcessingDialog();
      if (mounted) {
        await showIosMessageDialog(
          context,
          title: 'Unable to import file',
          message: '$e',
        );
      }
    }
  }

  void _navigateToDetail({
    required String title,
    required List<GuideStep> steps,
    required VoidCallback onStart,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => GuideDetailScreen(
          title: title,
          steps: steps,
          onStart: () {
            Navigator.pop(context); // Close detail screen
            onStart(); // Execute action
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'How to start',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
          children: [
            _buildActionRow(
              icon: Icons.list_alt,
              color: Colors.blueAccent,
              title: 'Manual selection of service',
              subtitle:
                  'Browse our curated list of popular services to quickly add subscriptions with pre-filled details like icons and colors.',
              onTap: () => _navigateToDetail(
                title: 'Manual Selection',
                steps: [
                  GuideStep(
                    title: 'Choose from the catalog',
                    description:
                        'Browse our curated list of popular services. We have hundreds of icons and colors ready for you.',
                    icon: Icons.list_alt,
                    imagePath: 'assets/guides/manual-selection-1.png',
                    color: Colors.blueAccent,
                  ),
                  GuideStep(
                    title: 'Select your service',
                    description:
                        'Select your service from the list. It will auto-fill the name, icon, and default color.',
                    icon: Icons.touch_app,
                    imagePath: 'assets/guides/manual-selection-2.png',
                    color: Colors.blueAccent,
                  ),
                  GuideStep(
                    title: 'Confirm the details',
                    description:
                        'Enter the amount and billing cycle, and you are done!',
                    icon: Icons.check_circle,
                    imagePath: 'assets/guides/manual-selection-3.png',
                    color: Colors.blueAccent,
                  ),
                ],
                onStart: () => context.push('/add'),
              ),
            ),
            const SizedBox(height: 16),
            _buildActionRow(
              icon: Icons.edit_note,
              color: Colors.orangeAccent,
              title: 'Manual entry of service',
              subtitle:
                  'Create a custom subscription from scratch if you can\'t find your service in the list.',
              onTap: () => _navigateToDetail(
                title: 'Manual Entry',
                steps: [
                  GuideStep(
                    title: 'Create a custom service',
                    description:
                        'Can\'t find your service in our list? No problem. Create a custom subscription from scratch.',
                    icon: Icons.edit_note,
                    imagePath: 'assets/guides/manual-entry-1.png',
                    color: Colors.orangeAccent,
                  ),
                  GuideStep(
                    title: 'Make it recognizable',
                    description:
                        'Enter the name, amount, and choose a custom icon and color to make it yours.',
                    icon: Icons.palette,
                    imagePath: 'assets/guides/manual-entry-2.png',
                    color: Colors.orangeAccent,
                  ),
                  GuideStep(
                    title: 'Set the schedule',
                    description:
                        'Set the billing cycle and renewal date to keep track specifically for your needs.',
                    icon: Icons.calendar_today,
                    imagePath: 'assets/guides/manual-entry-3.png',
                    color: Colors.orangeAccent,
                  ),
                ],
                onStart: () async {
                  if (!await PremiumAccess.require(context) || !mounted) return;
                  context.push(
                    '/add_subscription?t=${DateTime.now().millisecondsSinceEpoch}',
                    extra: {'isCustomSubscription': true},
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            _buildActionRow(
              icon: Icons.camera_alt,
              color: Colors.purpleAccent,
              title: 'Import from photo',
              subtitle:
                  'Take a photo of a renewal bill or receipt. We\'ll automatically extract the details like amount and date.',
              onTap: () => _navigateToDetail(
                title: 'Import from Photo',
                steps: [
                  GuideStep(
                    title: 'Scan a bill or receipt',
                    description:
                        'Using generic ML models, we can scan your paper bills or receipts.',
                    icon: Icons.camera_alt,
                    imagePath: 'assets/guides/photo-import-1.png',
                    color: Colors.purpleAccent,
                  ),
                  GuideStep(
                    title: 'Keep the document clear',
                    description:
                        'Take a clear photo of your renewal notice or receipt.',
                    icon: Icons.crop_free,
                    imagePath: 'assets/guides/photo-import-2.png',
                    color: Colors.purpleAccent,
                  ),
                  GuideStep(
                    title: 'Review extracted details',
                    description:
                        'Our AI will try to detect the Service Name, Amount, and Next Renewal Date for you.',
                    icon: Icons.auto_awesome,
                    imagePath: 'assets/guides/photo-import-3.png',
                    color: Colors.purpleAccent,
                  ),
                ],
                onStart: _scanDocument,
              ),
            ),
            const SizedBox(height: 16),
            _buildActionRow(
              icon: Icons.upload_file,
              color: Colors.greenAccent,
              title: 'Import from file',
              subtitle:
                  'Upload a PDF bank statement or CSV file to analyze and detect recurring payments automatically.',
              onTap: () => _navigateToDetail(
                title: 'Import from File',
                steps: [
                  GuideStep(
                    title: 'Select your statement',
                    description:
                        'Have a bank statement PDF or CSV? We can analyze it to find all your subscriptions at once.',
                    icon: Icons.upload_file,
                    imagePath: 'assets/guides/file-import-1.png',
                    color: Colors.greenAccent,
                  ),
                  GuideStep(
                    title: 'Processed privately',
                    description:
                        'Upload your file. We process it securely on your device—no data leaves your phone.',
                    icon: Icons.shield,
                    imagePath: 'assets/guides/file-import-2.png',
                    color: Colors.greenAccent,
                  ),
                  GuideStep(
                    title: 'Review recurring payments',
                    description:
                        'Review the detected recurring payments and add them to your tracker in one click.',
                    icon: Icons.playlist_add_check,
                    imagePath: 'assets/guides/file-import-3.png',
                    color: Colors.greenAccent,
                  ),
                ],
                onStart: _importFile,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionRow({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Bounceable(
      onTap: onTap,
      scaleFactor: 0.98,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF17171C),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF29282F)),
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: color, size: 28),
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
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.62),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }
}
