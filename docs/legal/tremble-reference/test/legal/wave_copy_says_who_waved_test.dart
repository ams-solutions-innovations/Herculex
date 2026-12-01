// A wave is not secret. `onWaveCreated` sends the recipient "[Name] waved"
// with the sender's photo (INCOMING_WAVE_STRINGS), whatever their plan, and the
// Matches tab lists everyone who waved. The "How it works" wave article told
// users the opposite in all nine languages: "nothing happens — nothing at all —
// until they wave back" and "they never learn anything more about you".
//
// These guards assert on `t(key, code)` VALUES, never on source lines.
import 'package:flutter_test/flutter_test.dart';
import 'package:tremble/src/core/translations.dart';

/// The sentence fragments that made the claim, one or more per language.
const _falseFragments = <String, List<String>>{
  'en': [
    'Waving does nothing on its own',
    'nothing happens — nothing at all',
    'they never learn anything more about you',
    'nothing happens unless they wave too',
  ],
  'sl': [
    'Pomah sam po sebi ne naredi ničesar',
    'se ne zgodi nič — prav nič',
    'o tebi nikoli ne izve nič več',
    'vendar se ne zgodi nič, dokler ne pomaha tudi on',
  ],
  'de': [
    'Ein Wink allein bewirkt nichts',
    'passiert nichts — gar nichts',
    'erfährt sie nie mehr über dich',
    'aber es passiert nichts, solange sie nicht ebenfalls winkt',
  ],
  'it': [
    'Un saluto da solo non fa niente',
    'non succede niente — proprio niente',
    'non saprà mai altro di te',
    'ma non succede niente a meno che non ricambi',
  ],
  'fr': [
    'Un signe tout seul ne fait rien',
    'il ne se passe rien — rien du tout',
    'elle n\'apprendra jamais rien de plus sur toi',
    'mais il ne se passe rien tant qu\'elle n\'en fait pas un aussi',
  ],
  'hr': [
    'Mahanje samo po sebi ne radi ništa',
    'ne događa se ništa — baš ništa',
    'nikad neće saznati ništa više o tebi',
    'ali ništa se ne događa dok i ona ne mahne',
  ],
  'sr': [
    'Mahanje samo po sebi ne radi ništa',
    'ne događa se ništa — baš ništa',
    'nikad neće saznati ništa više o tebi',
    'ali ništa se ne događa dok i ona ne mahne',
  ],
  'hu': [
    'Egy integetés önmagában nem csinál semmit',
    'nem történik semmi — egyáltalán semmi',
    'sosem tud meg többet rólad',
    'de semmi nem történik, amíg ő is nem integet',
  ],
  'es': [
    'Saludar no hace nada por sí solo',
    'no pasa nada —absolutamente nada—',
    'jamás sabrá nada más de ti',
    'pero no pasa nada a menos que la otra persona también salude',
  ],
};

const _waveKeys = ['hiw_waves_tldr', 'hiw_waves_what', 'hiw_waves_trouble'];

/// Old onboarding carousel copy. No screen reads these keys (the login screen
/// uses only `onb1_title`; the registration intro has its own keys), and
/// `onb4_body` said "no one knows you waved until it's mutual".
const _deadOnboardingKeys = [
  'onb1_body',
  'onb2_title',
  'onb2_body',
  'onb3_title',
  'onb3_body',
  'onb4_title',
  'onb4_body',
];

void main() {
  final languages = availableLanguages.map((l) => l['code']!).toList();

  test('the list covers every shipped language', () {
    expect(_falseFragments.keys.toSet(), languages.toSet());
  });

  for (final lang in languages) {
    test('$lang: the wave article no longer says a wave is secret', () {
      final offenders = <String>[];
      for (final key in _waveKeys) {
        final value = t(key, lang);
        for (final fragment in _falseFragments[lang]!) {
          if (value.contains(fragment)) offenders.add('$key: "$fragment"');
        }
      }
      expect(offenders, isEmpty);
    });

    test('$lang: the wave article is translated, not an English copy', () {
      if (lang == 'en') return;
      for (final key in _waveKeys) {
        expect(t(key, lang), isNot(t(key, 'en')), reason: key);
      }
    });

    test('$lang: the dead onboarding carousel keys are gone', () {
      expect(translationKeysFor(lang).intersection(_deadOnboardingKeys.toSet()),
          isEmpty);
    });
  }

  test('en: the article says the other person is told who waved', () {
    expect(t('hiw_waves_tldr', 'en'), contains('sees who waved'));
    expect(t('hiw_waves_what', 'en'), contains('your name and photo'));
    expect(
        t('hiw_waves_trouble', 'en'), contains('They will see that you waved'));
  });

  test('the login screen still has its one carousel title', () {
    for (final lang in languages) {
      expect(translationKeysFor(lang), contains('onb1_title'), reason: lang);
    }
  });
}
