import 'package:flutter_test/flutter_test.dart';
import 'package:tremble/src/core/translations.dart';

/// Guards the informal address register in the three Slavic locales.
///
/// WHY THIS EXISTS. Slovenian, Croatian and Serbian all distinguish informal
/// 2nd-person singular (*ti / tvoj / odaberi*) from polite 2nd-person plural
/// (*Vi / vaš / odaberite*). Tremble is written informally everywhere. Session
/// 150 found the two registers colliding on a single screen — `anonymity_mode_sub`
/// addressed the user as *Vi* directly beside new *ti* copy — and enumerated the
/// rest as debt D-91 at "~20 keys". A mechanical sweep at the start of session
/// 151 found 85: the enumeration was built by reading screens, and formal
/// address does not need a pronoun to happen. `safe_zone_title` ("Nahajate se v
/// varni coni") and `logout_confirm` ("Jeste li sigurni…") carry no *Vi* at all
/// — the politeness is in the verb ending alone. That is what this guard sees
/// and a reader scanning for *Vaš* does not.
///
/// THE HARD PART is that the same forms are also the ordinary plural. Tremble's
/// copy addresses two people at once more often than most apps do: "*neko od
/// vas* prekine traženje" (whichever of you two stops searching), "*vaši putevi*
/// ukrstili" (yours and theirs), "Oboje *ste* poslali val". Those are correct
/// and rewriting them to singular would be the defect. So this is not a
/// find-and-replace: every hit must be classified, and the ones that are
/// legitimately plural are listed below by key with the reason.
///
/// WHAT THIS DOES NOT CATCH, and do not read a green as covering:
///   * register in de / it / fr / hu — German's *Sie/du* split is the same
///     problem and is not swept here; nothing has audited those.
///   * a formal construction that uses neither a *v*-pronoun nor a 2pl verb
///     ending (a passive or impersonal rephrasing can be stiff without being
///     grammatically formal).
///   * whether the informal copy is *good* — only that it is informal.
/// Only a native speaker clears those.
void main() {
  /// Locales whose copy must be informal. de/it/fr/hu are deliberately absent:
  /// see "WHAT THIS DOES NOT CATCH".
  const informalLocales = <String>['sl', 'hr', 'sr'];

  /// Polite-address markers, in two families.
  ///
  /// 1. Pronouns and possessives — *vaš / vam / vas / vama*, and the two
  ///    politeness openers *Molimo* / *Prosimo* that only ever precede a 2pl
  ///    imperative in this file.
  /// 2. Verb morphology — the 2nd-person-plural present and imperative endings
  ///    `-ate -ete -ite -jte`, plus the auxiliaries `ste / niste / biste` and
  ///    the Slovenian future `boste`. Family 2 is the half that matters: it is
  ///    what the session-150 enumeration could not see.
  ///
  /// Both families over-match by design — `koordinate`, `Cigarete` and
  /// `Uvjete` are nouns, `ukrste` and `koriste` are 3rd-person plural. The
  /// allow-list below carries every such key with its reason, so the cost of
  /// over-matching is paid once, in writing, rather than by loosening the
  /// pattern until it stops seeing real defects.
  ///
  /// The character class accepts a capital first letter on purpose. The first
  /// draft of this guard did not, and it was green — but only because the copy
  /// had already been fixed. `Odaberite spol` starts its 2pl imperative at a
  /// sentence boundary, and a class of `[a-z]+` cannot match from `O`, so the
  /// single most common shape of formal address in this file would have been
  /// invisible to a guard that reported it was checking for exactly that.
  final marker = RegExp(
    r'\b(Va[šs]\w*|va[šs]\w*|[Vv]am|[Vv]ama|Molimo|molimo|Prosimo|prosimo'
    r'|ste|Ste|niste|Niste|biste|Biste'
    r'|[a-zšđčćžA-ZŠĐČĆŽ][a-zšđčćž]+(ate|ete|ite|jte|ste))\b',
  );

  /// Keys that match the pattern and are CORRECT as they stand.
  ///
  /// Two reasons only. Anything else belongs in the copy, not here — adding a
  /// key to this list to make the suite green is the failure mode this guard
  /// exists to prevent.
  const allowed = <String, String>{
    // ── Genuine 2nd-person PLURAL: the sentence addresses the user and their
    //    match together. Rewriting these to singular would be a mistranslation.
    'calib2_body':
        'plural: "briše se čim netko od vas prekine traženje" — whichever of '
            'you two stops searching.',
    'disclosure_bg_location_body':
        'plural: same "netko od vas" clause as calib2_body.',
    'anon_info_mutual_body':
        'plural: "nećete se pojaviti … jedno drugome" — neither of you two.',
    'both_sent_wave':
        'plural: "Oboje ste poslali val" — you both. The en source is "You '
            'both sent a wave".',
    'match_greeted_both':
        'plural: "Ti i {name} ste se pozdravili" — you and your match, two '
            'people. Slovenian uses the dual ("sta") and does not match; hr '
            'and sr have no dual, so 2pl is the only correct form here.',

    // ── Not address at all: the pattern hit a noun or a 3rd-person verb.
    'nicotine_cigarettes': 'noun: "Cigarete" (nominative plural).',
    'prompt_5_ex': 'noun: "spontane izlete/izlete" (accusative plural).',
    'terms_gate_tos': 'noun: "Uvjete korištenja" (accusative).',
    'password_not_valid': 'noun: "sve uvjete"; verb is 3sg "ispunjava".',
    'permission_gate_location_body': 'noun: "koordinate" (accusative plural).',
    'safe_zone_info_privacy_body': 'noun: "koordinate" (accusative plural).',
    'tutorial_step3_popup_desc':
        'adjective: "odkrite osebe" (discovered people), not a 2pl verb.',
    'near_miss_empty_sub': '3pl: "kad se putovi ukrste".',
    'tutorial_step2_desc': '3pl: "ljudi koji koriste Tremble".',
    'anon_info_device_body': '3pl: "brojevi … koriste".',
  };

  for (final lang in informalLocales) {
    test('$lang addresses the user informally', () {
      final offenders = <String, String>{};

      for (final key in translationKeysFor(lang)) {
        if (allowed.containsKey(key)) continue;
        final value = t(key, lang);
        if (marker.hasMatch(value)) offenders[key] = value;
      }

      expect(
        offenders,
        isEmpty,
        reason: 'These $lang strings address the user formally (Vi), but the '
            'app is informal (ti) everywhere else — the same screen can end up '
            'doing both. Rewrite them in 2nd-person singular. If a hit is a '
            'genuine PLURAL ("one of you two", "your paths and theirs") or a '
            'noun the pattern over-matched, add it to `allowed` WITH ITS '
            'REASON instead. Do not loosen the pattern.',
      );
    });
  }

  test('the allow-list stays honest', () {
    // An entry that no longer matches anything is either a key that was
    // rewritten (so the exemption is stale) or a key that was deleted. Either
    // way it should go, otherwise the list slowly becomes a place where real
    // offenders can hide behind a plausible-looking reason.
    final unused = <String>[];
    for (final key in allowed.keys) {
      final stillMatches = informalLocales.any(
        (lang) =>
            translationKeysFor(lang).contains(key) &&
            marker.hasMatch(t(key, lang)),
      );
      if (!stillMatches) unused.add(key);
    }

    expect(
      unused,
      isEmpty,
      reason: 'These keys are exempted but no longer match the marker pattern '
          'in any informal locale. Delete their entries from `allowed`.',
    );
  });
}
