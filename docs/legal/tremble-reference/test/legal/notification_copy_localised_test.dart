import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tremble/src/core/translations.dart';

/// Guards the notification and in-app error surfaces against Slovenian
/// literals.
///
/// The app ships eight locales at full key parity and is listed in eight
/// languages, but every string the notification layer showed was a Slovenian
/// literal: Run Club titles and bodies, the idle nudge, the action buttons on
/// both platforms, and the Android channel names that appear in system
/// settings. A German or Croatian user received Slovenian push copy. The pair
/// behind `idle_nudge_*` is sent by a scheduled nudge that fires for every user
/// with the radar on, so this was not an edge case.
///
/// Two things are asserted, because they fail independently: the keys exist in
/// every locale, and the call sites actually reach for them.
void main() {
  /// Every key added for the notification surface.
  const notificationKeys = <String>[
    'run_club_action_activate',
    'run_club_action_ignore',
    'run_club_action_deactivate',
    'run_club_action_keep_active',
    'run_club_detected_title',
    'run_club_detected_body',
    'run_club_off_title',
    'run_club_off_body',
    'run_club_still_active_title',
    'run_club_still_active_body',
    'idle_nudge_maybe_nearby',
    'idle_nudge_radar_active',
    'channel_proximity_name',
    'channel_wave_name',
    'channel_match_name',
  ];

  /// In-app error copy. Same defect, a different surface: these were bare
  /// Slovenian literals with no locale handling at all, so a German user got a
  /// Slovenian snackbar when a save or a wave failed.
  const errorKeys = <String>[
    'error_generic_retry',
    'error_wave_not_sent',
    'error_user_not_signed_in',
    'error_connection_or_permission_retry',
    'error_account_delete_failed',
    'error_safe_zone_save_failed',
    'match_greeted_both',
    'error_reset_invalid_email',
    'error_reset_network',
    'error_reset_too_many',
    'error_reset_generic',
    'error_enter_valid_email',
  ];

  final locales = availableLanguages.map((l) => l['code']!).toList();

  test('every notification key exists in every shipped locale', () {
    // Rule #286: asserting `t(key, locale)` is non-empty proves nothing --
    // t() falls back to English, so a locale missing the key returns the
    // English string, which is non-empty, unequal to the key, and differs
    // between locales exactly as a real translation would. Only membership of
    // the locale's own key set can see the hole.
    expect(locales.length, greaterThanOrEqualTo(8),
        reason: 'expected the eight shipped locales, found ${locales.length}');

    final missing = <String>[];
    for (final lang in locales) {
      final keys = translationKeysFor(lang);
      for (final key in [...notificationKeys, ...errorKeys]) {
        if (!keys.contains(key)) missing.add('$lang/$key');
      }
    }

    expect(missing, isEmpty,
        reason: 'these locales fall back to English for a push notification: '
            '${missing.join(', ')}');
  });

  test('no Slovenian literal is left on the notification surface', () {
    // The channel name alone appeared in four places across two files, so
    // fixing one and missing the others would leave differently-named channels
    // in system settings. A source scan is what catches that; a key-presence
    // check cannot, because the keys can exist while a call site still holds
    // its literal.
    const files = <String>[
      'lib/src/core/background_service.dart',
      'lib/src/core/notification_service.dart',
      'lib/src/features/auth/presentation/forgot_password_screen.dart',
      'lib/src/features/match/presentation/wave_controller.dart',
      'lib/src/features/settings/presentation/settings_screen.dart',
      'lib/src/features/safety/presentation/safe_zones_screen.dart',
      'lib/src/features/dashboard/presentation/run_recap_screen.dart',
      'lib/src/features/dashboard/presentation/widgets/live_run_card.dart',
      'lib/src/features/match/presentation/widgets/match_notification_pill.dart',
    ];

    // Slovenian that appeared here, including the two forms no single search
    // finds: 'Tremble — Mahanje' carries no diacritic, and the Run Club titles
    // share no word with the proximity copy.
    // Two clauses, because neither alone is sufficient -- this is the trap
    // that made the backlog row wrong three times. A diacritic sweep misses
    // 'Tremble — Mahanje' and 'Zaznali smo tek', which are Slovenian with no
    // accented character; a word list misses anything phrased differently.
    // Case-insensitive: an earlier version of this guard spelled one
    // alternative in lower case and sailed past the same sentence capitalised.
    final slovenian = RegExp(
      r"'[^']*("
      r"[čžšČŽŠ]"
      r"|\bbližini\b|\bmahanje\b|\bzaznali\b|\bvklopi\b|\bprezri\b|\bizklopi\b"
      r"|\bpusti aktivno\b|\bvživo\b|\bmogoče\b|\bkončal\b|\bdober tek\b"
      r"|\bposkusi znova\b|\bni uspelo\b|\bni bilo mogoče\b|\bni bil poslan\b"
      r"|\bni prijavljen\b|\bpreveri\b|\bpočakaj\b|\bpozdrav\b|\bpovezave\b"
      r")[^']*'",
      caseSensitive: false,
    );

    final offenders = <String>[];
    for (final path in files) {
      final lines = File(path).readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        final hit = slovenian.firstMatch(line);
        if (hit != null) offenders.add('$path:${i + 1}  ${hit.group(0)}');
      }
    }

    expect(offenders, isEmpty,
        reason: 'user-facing Slovenian still hardcoded:\n'
            '${offenders.join('\n')}');
  });

  test('the background isolate re-reads the language instead of caching it',
      () {
    // Rule #240: the background isolate holds its own SharedPreferences
    // snapshot, taken when it started. It outlives language changes made in
    // the UI isolate, so without reload() it would keep sending copy in a
    // language the user has since left -- a no-op fix that looks correct.
    final src = File('lib/src/core/background_service.dart').readAsStringSync();

    expect(src, contains('Future<String> _notificationLanguage('),
        reason: 'the isolate language helper is gone');

    final helper = RegExp(
      r'Future<String> _notificationLanguage\(SharedPreferences prefs\) async \{(.*?)\n\}',
      dotAll: true,
    ).firstMatch(src);
    expect(helper, isNotNull, reason: 'could not read _notificationLanguage');
    expect(helper!.group(1), contains('await prefs.reload()'),
        reason: 'without reload() the isolate reads a stale language snapshot');
  });
}
