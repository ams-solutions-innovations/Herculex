/// Keeps sleep insights from sounding like a diagnosis (spec §5): they say
/// what moved and what might go with it, never what the user has.
///
/// [patterns] is the single list of banned wording. A single space matches any
/// run of whitespace; every entry is matched on word boundaries,
/// case-insensitively. The server's copy of this list (`sleep_coach_guard.ts`)
/// is compared with it by a Deno test.
abstract final class SleepClaimGuard {
  static const List<String> patterns = [
    'you have',
    r"you(?:['’]re| are) (?:sick|ill|getting sick)",
    r'diagnos\w*',
    'detected',
    'proves?',
    r'guarantee\w*',
    'apnea',
    'covid',
    'infection',
    'disorder',
    'disease',
    'overtraining syndrome',
    'burnout',
    r'\d+\s?% (?:chance|probability|risk)',
  ];

  static final RegExp _regex = RegExp(
    '\\b(?:${patterns.map((p) => p.replaceAll(' ', r'\s+')).join('|')})\\b',
    caseSensitive: false,
  );

  /// The first banned phrase found in [texts] (lower-cased), or null.
  static String? firstViolation(Iterable<String> texts) {
    for (final text in texts) {
      final match = _regex.firstMatch(text);
      if (match != null) return match.group(0)!.toLowerCase();
    }
    return null;
  }
}
