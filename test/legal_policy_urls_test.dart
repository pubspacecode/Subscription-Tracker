import 'package:flutter_test/flutter_test.dart';
import 'package:subscription_tracker/core/presentation/legal_screen.dart';

void main() {
  test('policy links use the Renewlia website URLs', () {
    expect(
      LegalContent.privacyUrl.toString(),
      'https://subscription-tracker-web-pi.vercel.app/privacy.html',
    );
    expect(
      LegalContent.termsUrl.toString(),
      'https://subscription-tracker-web-pi.vercel.app/terms.html',
    );
  });
}
