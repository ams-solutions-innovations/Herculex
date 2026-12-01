import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tremble/src/core/translations.dart';

/// Guards against re-introducing an absolute "we never store your location"
/// claim in user-facing copy.
///
/// The claim is FALSE. `updateFinderLocation` writes raw `lat`/`lng` to
/// `matches/{matchId}/finder/{uid}` during an active Precision Finding session
/// (`functions/src/modules/matches/finder.functions.ts:215-221`). The record is
/// opt-in, expires after `FINDER_TTL_MS` = 120 s, is deleted on opt-out, and is
/// unreadable by every client (`firestore.rules:184-186`) — but it exists.
///
/// It shipped in three places in this app and six on the marketing site before
/// anyone noticed, so it demonstrably re-grows. Copy may describe the storage
/// honestly; it may not deny that it happens.
void main() {
  group('privacy copy makes no absolute no-storage claim', () {
    /// Phrases that assert location is never persisted, in EN and SL.
    final forbidden = <RegExp>[
      RegExp(r'never stored', caseSensitive: false),
      RegExp(r'never be stored', caseSensitive: false),
      RegExp(r'are never written', caseSensitive: false),
      RegExp(r'nikoli ne shranjuj', caseSensitive: false),
      RegExp(r'se ne shranjujejo', caseSensitive: false),
      // S199. The claim does not need the word "stored" to be made. The
      // location consent tile said "never my exact coordinates" — the same
      // falsehood, in the one place the user is asked to AGREE to it — and
      // every pattern above walked straight past it. Match the object of the
      // denial, not one verb it happens to use.
      RegExp(r'never (?:my|your|their|the) exact', caseSensitive: false),
      RegExp(r'nikoli .{0,24}(?:to[cč]n|natan[cč]n)', caseSensitive: false),
      RegExp(r'nikada .{0,24}to[cč]n', caseSensitive: false),
    ];

    /// Claims about *passwords* not being stored are true and unrelated.
    final exempt = RegExp(r'password', caseSensitive: false);

    test('no forbidden phrase appears in a lib/ string literal', () {
      final offenders = <String>[];

      final dartFiles = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));

      for (final file in dartFiles) {
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          final trimmed = line.trimLeft();

          // Comments explain the architecture; they are allowed to discuss it.
          if (trimmed.startsWith('//') || trimmed.startsWith('///')) continue;
          // Only string literals reach a user.
          if (!line.contains("'") && !line.contains('"')) continue;
          if (exempt.hasMatch(line)) continue;

          for (final pattern in forbidden) {
            if (pattern.hasMatch(line)) {
              offenders.add('${file.path}:${i + 1} — ${trimmed.trim()}');
              break;
            }
          }
        }
      }

      expect(
        offenders,
        isEmpty,
        reason:
            'Precision Finding stores exact coordinates for up to 2 minutes '
            '(finder.functions.ts:215-221). User-facing copy must not deny it. '
            'Describe the 2-minute, opt-in, unreadable-by-anyone storage '
            'instead.\nOffending copy:\n${offenders.join('\n')}',
      );
    });

    /// The scan above reads `lib/` line by line, so it can only ever see a
    /// claim that fits on ONE line. Every translation in `translations.dart`
    /// is wrapped across several adjacent string literals, which means a
    /// denial split at the wrap point — `'... never my '` / `'exact
    /// coordinates ...'` — is invisible to it. That is not hypothetical: the
    /// wrap column is chosen by `dart format`, so whether a given claim is
    /// caught is decided by how long the preceding words happen to be.
    ///
    /// This closes it by checking the ASSEMBLED value of every key in every
    /// locale, which is the string a user actually reads.
    test('no forbidden phrase appears in an assembled translation value', () {
      final offenders = <String>[];

      for (final lang in availableLanguages.map((l) => l['code']!)) {
        for (final key in translationKeysFor(lang)) {
          final value = t(key, lang);
          for (final pattern in forbidden) {
            if (pattern.hasMatch(value)) {
              offenders.add('$lang/$key — $value');
              break;
            }
          }
        }
      }

      expect(
        offenders,
        isEmpty,
        reason: 'A translation denies that exact coordinates are ever stored. '
            'Precision Finding stores them for up to 2 minutes '
            '(finder.functions.ts:215-221).\nOffending copy:\n'
            '${offenders.join('\n')}',
      );
    });
  });

  /// Guards the Anonymity Mode contact claims.
  ///
  /// `contact_service.dart:135-146` hashes every number with SHA-256 on the
  /// device and then SENDS the hash list to `onContactAnonymityCheck`, which
  /// does the comparison SERVER-side. So two things copy must not say:
  ///   1. that the numbers "never leave" the device — fingerprints derived
  ///      from them do, and Apple's definition of "collect" is transmission,
  ///      not retention (Rule #195);
  ///   2. that contacts cannot be reconstructed — a phone number has a ~10^7
  ///      keyspace for a known country code, so a SHA-256 of one is not
  ///      anonymous, it is pseudonymous, and GDPR treats it as personal data.
  ///
  /// The honest framing is the one now shipped: numbers become fingerprints on
  /// the device, only fingerprints are sent, and they are never kept.
  group('anonymity copy does not deny the contact-hash transmission', () {
    final forbidden = <RegExp>[
      RegExp(r'never leave', caseSensitive: false),
      RegExp(r'no way to reconstruct', caseSensitive: false),
      RegExp(r'ne zapustijo', caseSensitive: false),
      RegExp(r'verlassen es nie', caseSensitive: false),
      RegExp(r'non lo lasciano mai', caseSensitive: false),
      RegExp(r'ne le quittent jamais', caseSensitive: false),
      RegExp(r'ne napu\u0161taju', caseSensitive: false),
    ];

    test('no forbidden phrase appears in a lib/ string literal', () {
      final offenders = <String>[];
      final dartFiles = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));

      for (final file in dartFiles) {
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final trimmed = lines[i].trimLeft();
          if (trimmed.startsWith('//') || trimmed.startsWith('///')) continue;
          if (!lines[i].contains("'") && !lines[i].contains('"')) continue;
          for (final pattern in forbidden) {
            if (pattern.hasMatch(lines[i])) {
              offenders.add('${file.path}:${i + 1} — ${trimmed.trim()}');
              break;
            }
          }
        }
      }

      expect(offenders, isEmpty,
          reason: 'Contact fingerprints ARE transmitted off the device '
              '(contact_service.dart:143). Copy may describe the hashing '
              'honestly; it may not deny the transmission.\n'
              '${offenders.join('\n')}');
    });
  });

  /// Rule #171 — a retention TTL is storage limitation (Art. 5(1)(e)); it is
  /// not erasure (Art. 17). Firestore TTL deletion is a best-effort background
  /// sweep ("typically within 24 hours after its expiration date"), so copy may
  /// say a record EXPIRES after N and is deleted automatically thereafter — it
  /// may never say the record IS DELETED after N, or is stored "for at most N",
  /// both of which read as a hard ceiling the database does not promise.
  ///
  /// The pre-existing guard above catches exactly one failure mode: an absolute
  /// "never stored" claim. It reported green while two screens stated a hard
  /// 2-minute ceiling, which is the same shape as D-85 — a guard that catches
  /// one failure mode reads as coverage. This group closes the second mode.
  group('retention copy carries the Rule #171 expiry hedge', () {
    /// Consent-bearing strings that state a retention duration. These are code
    /// assertions sourced from docs/legal/data-truth-table.md (L1: 24 h TTL on
    /// the coarse cell; L2: 120 s TTL on Precision Finding coordinates), not
    /// marketing copy.
    const retentionKeys = <String>[
      'permission_gate_location_body',
      'safe_zone_info_privacy_body',
      // Added S149. Both stated deletion as a hard fact and were live:
      // calib2_body ("on a short TTL" / "deleted as soon as you meet") on the
      // onboarding calibration slide, disclosure_bg_location_body ("cleared
      // within hours") on the background-location disclosure. The second was
      // wrong twice — it asserted deletion AND understated the 24 h TTL.
      'calib2_body',
      'disclosure_bg_location_body',
    ];

    /// Stems meaning "expires" in each shipped locale. A retention string must
    /// contain at least one, so the hedge cannot be dropped in translation.
    const expiryStems = <String, List<String>>{
      'en': ['expire'],
      'sl': ['pote'],
      'de': ['ablauf', 'läuft'],
      'it': ['scad'],
      'fr': ['expir'],
      'hr': ['istje', 'istek'],
      'sr': ['istič', 'istek'],
      'hu': ['lejár'],
      'es': ['caduc'],
    };

    final codes = availableLanguages.map((l) => l['code']!).toList();

    test('every shipped locale has an expiry stem registered', () {
      // Guards the guard: adding a 9th locale must not silently skip it.
      expect(
        codes.toSet().difference(expiryStems.keys.toSet()),
        isEmpty,
        reason: 'A locale ships with no expiry stem, so its retention copy '
            'would be checked against nothing. Add its stem above.',
      );
    });

    test('retention keys exist in every locale and carry the hedge', () {
      final offenders = <String>[];

      for (final key in retentionKeys) {
        for (final code in codes) {
          // Presence, not the returned string: t() falls back to English, so a
          // key missing from a locale renders English and would otherwise pass
          // the stem check on the English value. This is the D-85 failure mode.
          if (!translationKeysFor(code).contains(key)) {
            offenders.add('$code/$key — MISSING, falls back to English');
            continue;
          }

          final value = t(key, code).toLowerCase();
          final stems = expiryStems[code]!;
          if (!stems.any(value.contains)) {
            offenders.add(
              '$code/$key — no expiry stem (${stems.join(', ')}) in: $value',
            );
          }
        }
      }

      expect(offenders, isEmpty,
          reason: 'Retention copy must say the record EXPIRES after N and is '
              'deleted automatically thereafter.\n${offenders.join('\n')}');
    });

    /// D-146-1 — keys that answer a permission question the user is being
    /// asked right now. They carry no retention duration, so the expiry-stem
    /// check above cannot cover them; what they need is the OTHER half of
    /// Rule #260's fix — presence in every locale, so none of them silently
    /// renders English via t()'s fallback while the suite stays green.
    ///
    /// NOT covered by this check: whether the translation is accurate, or
    /// whether the claim it makes is still true of the code. Those need a
    /// human reading tremble_map_screen.dart, not a test.
    /// D-86 (S150). The My Gyms copy described a feature that does not exist:
    /// "Tremble activates Gym Mode automatically", "No check-in needed — it's
    /// fully automatic", and "automatically disabled the moment you leave the
    /// gym premises". None of the three is true. The geofence dwell fires a
    /// NOTIFICATION; the user taps it, which calls
    /// activateGymModeFromDwellTap -> activate() with MANUAL_GYM_MARKER. And
    /// the session ends on a 2 h TTL (gym.functions.ts:75 gymModeUntil), not on
    /// leaving. It also requires gymNotificationsEnabled.
    ///
    /// Asserted on English only: this pins the CLAIM, and the other locales are
    /// translations of it. A locale drifting from the claim is a translation
    /// bug a test cannot see — that still needs a speaker.
    test('the gym copy does not re-acquire the automatic-activation claim', () {
      const forbidden = <String>[
        'activates gym mode automatically',
        'fully automatic',
        'no check-in',
        'the moment you leave',
      ];
      final offenders = <String>[];
      for (final key in [
        'gym_info_what_body',
        'gym_info_location_body',
        'gym_info_control_body'
      ]) {
        final value = t(key, 'en').toLowerCase();
        for (final phrase in forbidden) {
          if (value.contains(phrase)) offenders.add('$key contains "$phrase"');
        }
      }
      // The positive half: the copy must still say how it really starts/ends.
      if (!t('gym_info_what_body', 'en')
          .toLowerCase()
          .contains('notification')) {
        offenders
            .add('gym_info_what_body no longer says a notification starts it');
      }
      if (!t('gym_info_control_body', 'en').toLowerCase().contains('2 hours')) {
        offenders.add('gym_info_control_body no longer states the 2 h expiry');
      }

      expect(offenders, isEmpty,
          reason: 'Gym Mode starts on a notification TAP and expires on a 2 h '
              'TTL. Copy must not claim otherwise.\n${offenders.join('\n')}');
    });

    /// D-85 (S150). The Art. 9 grant copy must use the term the STATUTE uses,
    /// not a colloquial synonym, because that is the word a supervisory
    /// authority reads. Sources are the official translations of Regulation
    /// (EU) 2016/679 Art. 7(3) and 9(2)(a), and for Serbia — which is not an
    /// EU member and has its own statute — the Zakon o zaštiti podataka o
    /// ličnosti, Arts. 15 and 17.
    ///
    /// This is why sr legitimately differs from hr: Croatian law says
    /// "privola" / "povlačenje", Serbian law says "pristanak" / "opoziv".
    /// They are not inconsistent with each other; each follows its own act.
    ///
    /// Caught here originally: sl said "soglasje/umik" and hr said
    /// "pristanak/opoziv" while permission_gate_gdpr_footnote — in the same
    /// file, same locales — already used the statutory "privolitev/preklic"
    /// and "privola/povući". The codebase knew the right word.
    test('Art. 9 consent copy uses each jurisdiction\'s statutory term', () {
      const consentStems = <String, List<String>>{
        'en': ['consent'],
        'sl': ['privol'],
        'hr': ['privol'],
        'sr': ['pristan'],
        'hu': ['hozzájárul'],
        'de': ['einwillig', 'willige'],
        'fr': ['consen'],
        'it': ['consent', 'consens'],
        'es': ['consentimiento'],
      };
      const withdrawalStems = <String, List<String>>{
        'en': ['withdraw'],
        'sl': ['preklic'],
        'hr': ['povu', 'povlač'],
        'sr': ['opoz'],
        'hu': ['visszavon'],
        'de': ['widerruf'],
        'fr': ['retir'],
        'it': ['revoc'],
        'es': ['retir'],
      };
      const art9Keys = <String>[
        'consent_art9_religion_v1',
        'consent_art9_ethnicity_v1',
      ];

      // Guards the guard: a 9th locale must not be checked against nothing.
      expect(codes.toSet().difference(consentStems.keys.toSet()), isEmpty);
      expect(codes.toSet().difference(withdrawalStems.keys.toSet()), isEmpty);

      final offenders = <String>[];
      for (final key in art9Keys) {
        for (final code in codes) {
          final value = t(key, code).toLowerCase();
          if (!consentStems[code]!.any(value.contains)) {
            offenders.add('$code/$key — no statutory consent term '
                '(${consentStems[code]!.join('/')})');
          }
          if (!withdrawalStems[code]!.any(value.contains)) {
            offenders.add('$code/$key — no statutory withdrawal term '
                '(${withdrawalStems[code]!.join('/')})');
          }
        }
      }

      expect(offenders, isEmpty,
          reason: 'Art. 9 consent copy must use the statutory term for its '
              'jurisdiction.\n${offenders.join('\n')}');
    });

    test('consent-context keys are present in every locale', () {
      const consentContextKeys = <String>[
        'permission_gate_location_map_note',
        // D-85 (S150). These were absent from de/fr/hu/it/sr — five locales
        // read their Art. 9 consent in English because t() falls back
        // silently. consent_age_18 was additionally absent from hr.
        // The grant copy and the withdrawal copy are pinned together on
        // purpose: Art. 7(3) requires withdrawal to be as easy as granting,
        // which it is not if the withdrawal screen is in another language.
        'consent_art9_religion_v1',
        'consent_art9_ethnicity_v1',
        'consent_art9_learn_more',
        'consent_age_18',
        'privacy_consents_section_title',
        'privacy_consents_section_subtitle',
        'privacy_consents_religion_label',
        'privacy_consents_ethnicity_label',
        'privacy_consents_state_granted',
        'privacy_consents_state_withdrawn',
        'privacy_consents_state_never',
        'privacy_consents_withdraw_button',
        'privacy_consents_regrant_button',
        'privacy_consents_withdraw_religion_confirm',
        'privacy_consents_withdraw_ethnicity_confirm',
        'privacy_consents_confirm_button',
        'privacy_consents_cancel_button',
        'privacy_consents_version_label',
      ];

      final offenders = <String>[];
      for (final key in consentContextKeys) {
        for (final code in codes) {
          if (!translationKeysFor(code).contains(key)) {
            offenders.add('$code/$key — MISSING, falls back to English');
          }
        }
      }

      expect(offenders, isEmpty,
          reason: 'A key answering a live permission question must not render '
              'in a language the user did not choose.\n${offenders.join('\n')}');
    });

    test('no hard-ceiling retention phrasing in English retention copy', () {
      final hardCeiling = <RegExp>[
        RegExp(r'for at most \d', caseSensitive: false),
        RegExp(r'(is|are) deleted after \d', caseSensitive: false),
        RegExp(r'stored for (only )?\d+ (second|minute|hour)',
            caseSensitive: false),
      ];

      final offenders = <String>[];
      for (final key in retentionKeys) {
        final value = t(key, 'en');
        for (final pattern in hardCeiling) {
          if (pattern.hasMatch(value)) {
            offenders.add('en/$key — "${pattern.pattern}" matched in: $value');
          }
        }
      }

      expect(offenders, isEmpty,
          reason: 'A TTL is not a hard ceiling — the record can physically '
              'persist past expiry.\n${offenders.join('\n')}');
    });
  });

  /// Guards the Pulse Intercept photo retention claim, in every locale.
  ///
  /// "Destroyed after viewing" stopped being complete when report evidence
  /// shipped (S157, Truth Table row **E5c**). If the recipient reports a
  /// view-once photo, THEIR device uploads a copy to
  /// `reports/{reporterUid}/` and we keep it for
  /// `REPORT_EVIDENCE_RETENTION_DAYS` = 30 days
  /// (`photo_report.functions.ts:65`, `:114`). A photo nobody reports is
  /// never copied to us at all — so the claim is not wrong, it is
  /// *incomplete*, which is the harder kind to notice.
  ///
  /// The key this guards is currently rendered nowhere in `lib/` — it is
  /// defined in all eight locales and read by no widget. That is exactly why
  /// it needs a test: dead copy carries no symptom, so the day someone wires
  /// it into the send sheet, the false claim ships silently. Rule #262 in
  /// reverse — pin the corrected wording, not the defect.
  ///
  /// Per Rule #286 the key's PRESENCE is asserted through
  /// [translationKeysFor] before its value is read: `t()` falls back to
  /// English, so a locale whose entry was deleted would otherwise be scored
  /// against the English string and pass.
  group('intercept photo copy states the report exception', () {
    const key = 'send_photo_subtitle';
    final locales =
        availableLanguages.map((l) => l['code']!).toList(growable: false);

    test('every locale defines $key', () {
      final missing = locales
          .where((lang) => !translationKeysFor(lang).contains(key))
          .toList();
      expect(missing, isEmpty,
          reason: 'Locales missing $key would silently fall back to English '
              'and pass the value assertion below: ${missing.join(', ')}');
    });

    test('no locale claims the photo is gone unconditionally', () {
      // The retention figure, in the forms the eight locales use for it.
      final statesReportRetention = RegExp(r'30\s*(days|dni|dana|Tage|giorni|'
          r'jours|nap|días)');

      final offenders = <String>[];
      for (final lang in locales) {
        if (!translationKeysFor(lang).contains(key)) continue;
        final value = t(key, lang);
        if (!statesReportRetention.hasMatch(value)) {
          offenders.add('$lang/$key — $value');
        }
      }

      expect(
        offenders,
        isEmpty,
        reason: 'This copy tells the sender the photo is removed within a day '
            'at the latest. That is only true while nobody reports it: a '
            'reported photo is retained 30 days as moderation evidence '
            '(Truth Table E5c). Copy that gives the removal deadline must '
            'give the exception too.\nOffending copy:\n'
            '${offenders.join('\n')}',
      );
    });
  });

  /// BUG-ONBOARDING-SLIDES-FALSE-PROXIMITY-CLAIMS. The three registration intro
  /// slides described a radar the app does not have, on the first screens a
  /// user (and a store reviewer) sees:
  ///  * "BLE and GPS hybrid sensing" and "<2% battery impact": discovery is
  ///    server-side geohash distance; Bluetooth only confirms gym and event
  ///    crossings.
  ///  * "Proximity is calculated locally and discarded": it is computed on the
  ///    server (`scanProximityPairs`) from a coarse cell the server stores.
  ///  * "a 40-meter radius": the radii are RADIUS_FREE_M = 100 and
  ///    RADIUS_PRO_M = 250 (functions/src/modules/proximity/proximity.functions.ts).
  ///
  /// Per Rule #286 each key's PRESENCE is asserted through [translationKeysFor]
  /// before its value is read: `t()` falls back to English, so a locale whose
  /// entry was deleted would otherwise be scored against the English string.
  group('onboarding intro slides describe the radar as it works', () {
    const bodyKeys = ['calib1_body', 'calib2_body', 'calib3_body'];
    const titleKeys = ['calib1_title', 'calib2_title', 'calib3_title'];
    final locales =
        availableLanguages.map((l) => l['code']!).toList(growable: false);

    // The language's own rendering of "calculated locally" — read from the
    // text this replaces, one per locale.
    const calculatedLocally = <String, String>{
      'en': 'calculated locally',
      'sl': 'izračunana lokalno',
      'de': 'lokal berechnet',
      'it': 'calcolata localmente',
      'fr': 'calculée localement',
      'hr': 'računa lokalno',
      'sr': 'računa lokalno',
      'hu': 'helyben számoljuk',
      'es': 'se calcula en local',
    };

    // The slide titles named an "on-device" architecture the app does not have.
    const onDeviceTitle = <String, String>{
      'en': 'ON-DEVICE',
      'sl': 'ON-DEVICE',
      'de': 'ON-DEVICE',
      'it': 'ON-DEVICE',
      'fr': 'ON-DEVICE',
      'hr': 'ON-DEVICE',
      'sr': 'ON-DEVICE',
      'hu': 'ESZKÖZÖN BELÜLI',
      'es': 'EN EL DISPOSITIVO',
    };

    final bluetoothWord = RegExp(r'\bBLE\b');
    // "<2%", "pod 2%", "inferior al 2 %": a battery figure nobody measured.
    final batteryFigure = RegExp(r'(?<!\d)2\s?%');
    // "40-meter", "40 metara", "40 metrov", "40-Meter", "40 mètres", "40 méteres".
    final fortyMetres = RegExp(r'\b40[\s -]*m', caseSensitive: false);

    test('every locale defines all six keys', () {
      final missing = <String>[];
      for (final lang in locales) {
        for (final key in [...bodyKeys, ...titleKeys]) {
          if (!translationKeysFor(lang).contains(key))
            missing.add('$lang/$key');
        }
      }
      expect(missing, isEmpty, reason: missing.join(', '));
    });

    test('no slide claims BLE sensing, a battery figure or a 40 m radius', () {
      final offenders = <String>[];
      for (final lang in locales) {
        for (final key in bodyKeys) {
          final value = t(key, lang);
          if (bluetoothWord.hasMatch(value) ||
              batteryFigure.hasMatch(value) ||
              fortyMetres.hasMatch(value)) {
            offenders.add('$lang/$key — $value');
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });

    test('no slide says proximity is calculated on the device', () {
      final offenders = <String>[];
      for (final lang in locales) {
        for (final key in bodyKeys) {
          final value = t(key, lang);
          if (value.toLowerCase().contains(calculatedLocally[lang]!)) {
            offenders.add('$lang/$key — $value');
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });

    test('no slide title names an on-device architecture', () {
      final offenders = <String>[];
      for (final lang in locales) {
        for (final key in titleKeys) {
          final value = t(key, lang);
          if (value.toUpperCase().contains(onDeviceTitle[lang]!)) {
            offenders.add('$lang/$key — $value');
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });

    test('the range slide states the real radii, 100 m and 250 m', () {
      final offenders = <String>[];
      for (final lang in locales) {
        final value = t('calib3_body', lang);
        if (!value.contains('100') || !value.contains('250')) {
          offenders.add('$lang/calib3_body — $value');
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });
  });
}
