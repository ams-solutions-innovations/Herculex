import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:tremble/src/core/translations.dart';

/// Guards what the Safe Zones screen says against what the code does.
///
/// Until 2026-10-15 its privacy paragraph said, in all eight languages, that
/// coarse cells were synced (stopped 2026-08-26, D-96; Truth Table L4 says
/// "never transmitted") and that you could enter a nearby address instead of
/// your real one (the switch for that could not be turned on, and the code
/// used GPS either way).
void main() {
  final locales = availableLanguages.map((l) => l['code']!).toList();

  const newKeys = <String>[
    'safe_zone_label',
    'safe_zone_where_label',
    'safe_zone_source_here',
    'safe_zone_source_place',
    'safe_zone_place_hint',
    'safe_zone_place_note',
    'safe_zone_place_none',
    'safe_zone_place_pick_first',
    'safe_zone_save',
    'safe_zone_empty',
    'safe_zone_issue_limit',
  ];

  test('every Safe Zone sentence exists in every shipped language', () {
    // Membership, not t(): t() falls back to English (Rule #286).
    expect(locales.length, greaterThanOrEqualTo(8));
    final missing = [
      for (final lang in locales)
        for (final key in newKeys)
          if (!translationKeysFor(lang).contains(key)) '$lang/$key',
    ];
    expect(missing, isEmpty);
  });

  test('the zone label carries its number in every language', () {
    for (final lang in locales) {
      expect(t('safe_zone_label', lang), contains('{n}'), reason: lang);
      expect(t('safe_zone_issue_limit', lang), contains('{max}'), reason: lang);
    }
  });

  test('the typed-name keys are gone, so nothing can show a name again', () {
    for (final lang in locales) {
      final keys = translationKeysFor(lang);
      for (final key in [
        'safe_zone_name_label',
        'safe_zone_name_hint',
        'safe_zone_address_hint',
      ]) {
        expect(keys.contains(key), isFalse, reason: '$lang/$key');
      }
    }
  });

  test('the privacy paragraph no longer claims a sync, in any language', () {
    const syncStems = [
      'sync', // en, de "synchronisiert"
      'sinhroniz', // sl, sr
      'sinkroniz', // hr
      'sincroniz', // it
      'synchronis', // fr
      'szinkron', // hu
    ];
    for (final lang in locales) {
      final body = t('safe_zone_info_privacy_body', lang).toLowerCase();
      for (final stem in syncStems) {
        expect(body.contains(stem), isFalse, reason: '$lang says "$stem"');
      }
    }
  });

  test('the privacy paragraph names Google for the place search', () {
    for (final lang in locales) {
      expect(t('safe_zone_info_privacy_body', lang), contains('Google'),
          reason: lang);
      expect(t('safe_zone_place_note', lang), contains('Google'), reason: lang);
    }
  });

  test(
      'the legal text says Google learns which result was picked, because '
      'picking sends its place ID', () {
    // Fresh review, S240: the policy said Google receives "only the text you
    // type" for a Safe Zone. Picking a suggestion calls getPlaceDetails, which
    // sends that place's ID, so Google learns the chosen result, often a home.
    final places = File('lib/src/core/places_service.dart').readAsStringSync();
    expect(places.contains(r"Uri.parse('$_detailsEndpoint/$placeId')"), isTrue,
        reason: 'picking no longer sends the place ID: update the legal text '
            'and delete this guard');

    for (final path in [
      'docs/legal/privacy-policy.md',
      'docs/legal/PUBLISH-privacy-policy.md',
    ]) {
      final doc = File(path).readAsStringSync();
      expect(doc.contains('only the text you type'), isFalse, reason: path);
      expect(doc.contains('the text you type and the result you pick'), isTrue,
          reason: '$path: processor row');
      expect(doc.contains('Google learns which result you chose'), isTrue,
          reason: '$path: section 2.6');
    }
    final truthTable =
        File('docs/legal/data-truth-table.md').readAsStringSync();
    expect(truthTable.contains("**that place's ID**"), isTrue,
        reason: 'Truth Table L5');
  });
}
