import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

abstract final class LegalContent {
  static final privacyUrl = Uri.parse(
    'https://subscription-tracker-web-pi.vercel.app/privacy.html',
  );
  static final termsUrl = Uri.parse(
    'https://subscription-tracker-web-pi.vercel.app/terms.html',
  );

  static const privacy = '''Privacy Policy
Effective 18 October 2026

Subscription Tracker stores the subscriptions, amounts, categories, notes, payment labels and optional last four digits you enter on your device. It does not connect to your bank or process card payments.

You may choose to import PDF/CSV statements or photos. Text extraction and recognition are performed on your device. Imported content is used to suggest entries for you to review. Do not enter full card numbers, security codes or bank credentials.

On iOS, an optional backup sends your selected app data and images to your Apple iCloud Drive account. Local deletion does not remove existing cloud copies. Manage or delete those copies in iCloud Drive. Exporting a report shares its contents with the destination you choose.

Apple or Google handles premium payments. On iPhone and iPad, Premium access is checked on your device using purchase records signed by Apple. On Android, purchase evidence is sent to our verification service to check access. Store billing information remains governed by the store's policies.

Exchange-rate requests go to ExchangeRate-API. ML Kit may send device/app information, installation identifiers, diagnostic and usage information to Google. Recognition language models may require downloads. We do not use advertising SDKs or sell your subscription records.

Local records are retained until you delete them or uninstall the app, subject to device backups. Temporary exports may remain in the app cache until cleared by the app or operating system. iCloud retention is controlled through your Apple account.

Use Settings > Data > Delete Local Data to remove local records and settings. This does not cancel a paid subscription; use your store account to manage it. Documents shared outside the app must be removed from those destinations separately.

Contact: airsharetech@gmail.com
''';
  static const terms = '''Terms of Use
Effective 18 October 2026

Subscription Tracker is a personal recordkeeping and reminder tool. Entries, imported suggestions and exchange-rate conversions are estimates for you to review. The app does not confirm that a merchant charged you, cancel third-party services, or provide banking, investment or tax advice.

Reminders depend on operating-system permission, battery settings, device time zone and a finite queue of upcoming notifications. Open the app regularly to refresh that queue. You remain responsible for reviewing merchant billing dates and managing your subscriptions.

Premium provides additional active subscription entries beyond the free limit of three. Pricing and billing period are shown by your store before purchase. Subscriptions renew automatically unless cancelled through the store. Offers and trial eligibility, when available, are determined by the store. Cancelling normally leaves access until the paid period ends. Refunds are handled by Apple or Google.

You control the records and documents you enter and share. Keep a backup before replacing data. Permission to use the app does not grant rights to third-party brands or services.

For iOS purchases, Apple's Standard Licensed Application End User License Agreement also applies. Contact airsharetech@gmail.com for support.
''';
  static Uri get management => Uri.parse(
    Platform.isIOS
        ? 'https://apps.apple.com/account/subscriptions'
        : 'https://play.google.com/store/account/subscriptions?package=com.mb.pm.subscriptiontracker',
  );
}

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.privacy});
  final bool privacy;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(privacy ? 'Privacy Policy' : 'Terms of Use')),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: SelectableText(
        privacy ? LegalContent.privacy : LegalContent.terms,
      ),
    ),
  );
}

class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key});
  Future<void> _open(BuildContext context, bool privacy) async {
    final uri = privacy ? LegalContent.privacyUrl : LegalContent.termsUrl;
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Fall back to the bundled policy if the system browser cannot open it.
    }
    if (context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => LegalScreen(privacy: privacy)),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    children: [
      TextButton(
        onPressed: () => _open(context, true),
        child: const Text('Privacy Policy'),
      ),
      TextButton(
        onPressed: () => _open(context, false),
        child: const Text('Terms of Use'),
      ),
      if (Platform.isIOS)
        TextButton(
          onPressed: () => launchUrl(
            Uri.parse(
              'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/',
            ),
          ),
          child: const Text('Apple Standard EULA'),
        ),
    ],
  );
}
