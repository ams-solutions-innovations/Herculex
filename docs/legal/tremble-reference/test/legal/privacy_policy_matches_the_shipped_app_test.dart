import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The privacy policy is carried to the website by hand, so what it leaves out
/// is what users never read. On 2026-10-23 it had no word about promo codes
/// (and the Android install-referrer read behind them), about the Premium
/// head-count filter, or about the recap window, although the next build ships
/// all three. Each claim here is tied to the code line that makes it true, so
/// a change to the code reopens the wording.
void main() {
  final master = File('docs/legal/privacy-policy.md').readAsStringSync();
  final publish =
      File('docs/legal/PUBLISH-privacy-policy.md').readAsStringSync();
  String code(String path) => File(path).readAsStringSync();

  test('the publish copy is the policy, word for word', () {
    // The founder copies PUBLISH-privacy-policy.md whole into the website.
    expect(publish, master);
  });

  test('"Last updated" is a real, dated line', () {
    expect(
        RegExp(r'\*\*Last updated:\*\* \d{1,2} '
                r'(January|February|March|April|May|June|July|August|September|'
                r'October|November|December) 20\d\d')
            .hasMatch(master),
        isTrue);
  });

  test('promo codes: the install-referrer read, the record and who holds it',
      () {
    expect(
        code('lib/src/features/promo/application/pending_promo_code.dart')
            .contains('PlayInstallReferrer'),
        isTrue,
        reason: 'the app no longer reads the install referrer: update §2.14');
    expect(
        code('lib/src/features/promo/data/promo_repository.dart')
            .contains("data: {'code': code}"),
        isTrue,
        reason: 'the app now sends more than the code: update §2.14');

    expect(master, contains('### 2.14 Promo Codes'));
    expect(master, contains('Install Referrer'));
    expect(master, contains('Have a code?'));
    expect(master, contains('| Promo-code gift record (§2.14) |'));
    expect(master,
        contains('| Promo code saved on your phone (Android, §2.14) |'));
    expect(master, contains('free Premium a promo code gives (§2.14)'));
    expect(master, contains('Google Play\'s Install Referrer service'));
  });

  test('the recap window: ten minutes, and it is in the retention table', () {
    expect(
        code('functions/src/modules/recap/recap_window.ts')
            .contains('RECAP_WINDOW_MS = 10 * 60 * 1000;'),
        isTrue,
        reason: 'the recap window is no longer 10 minutes: update §2.6 and §4');
    expect(master, contains('**Recap window.**'));
    expect(master, contains('| Recap window (§2.6) |'));
  });

  test('the Premium head count: five or more, "<5" below, "0" for nobody', () {
    expect(
        code('functions/src/modules/proximity/heatmap.ts')
            .contains('MIN_CLUSTER = 5;'),
        isTrue,
        reason: 'the circle floor changed: update §2.4');
    expect(master, contains('**Counts of people who match you (Premium).**'));
    expect(master, contains('"<5"'));
  });
}
