import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards against re-introducing a fixed-European-timezone claim in the
/// Weekend Getaway copy.
///
/// The claim is FALSE as of 2026-08-08 (BLOCKER-LEGAL-004). The window runs
/// Friday 19:00 → Sunday 19:00 in the buyer's **own current** timezone:
/// every writer of the pass (`computeAccessUpdate` in `weekend_access.ts`) works
/// it out from `users/{uid}.timezone` via `getNextWeekendWindow`
/// (`functions/src/utils/weekend-window.ts`), and the client refreshes that
/// field on cold start and on any resume that sees a new device zone
/// (`lib/src/core/user_timezone_sync.dart`).
///
/// The server was fixed and the legal documents were updated. The paywall copy
/// was not, and kept telling every buyer in eight languages that the window ran
/// on Central European Time for four months — on the same screen Apple reviews
/// for Guideline 3.1.2, where subscription terms have to be accurate.
void main() {
  group('weekend window copy claims no fixed timezone', () {
    /// The CET/CEST claim as it was written in each shipped language.
    final forbidden = <RegExp>[
      RegExp(r'Central European', caseSensitive: false),
      RegExp(r'srednjeevropsk', caseSensitive: false), // sl
      RegExp(r'srednjoeurops', caseSensitive: false), // hr
      RegExp(r'srednjoevrops', caseSensitive: false), // sr
      RegExp(r'mitteleurop', caseSensitive: false), // de
      RegExp(r"Europa centrale", caseSensitive: false), // it
      RegExp(r'Europa Central', caseSensitive: false), // es/pt
      RegExp(r"Europe centrale", caseSensitive: false), // fr
      RegExp(r'közép-európai', caseSensitive: false), // hu
      RegExp(r'\bCES?T\b'), // the abbreviations themselves
    ];

    test('no fixed-timezone phrase appears in a lib/ string literal', () {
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

          // Comments may discuss the timezone architecture freely; only copy
          // that can reach a user's screen is constrained.
          if (trimmed.startsWith('//') || trimmed.startsWith('///')) continue;
          if (trimmed.startsWith('*') || trimmed.startsWith('/*')) continue;

          for (final pattern in forbidden) {
            if (pattern.hasMatch(line)) {
              offenders.add('${file.path}:${i + 1}: ${trimmed.trim()}');
              break;
            }
          }
        }
      }

      expect(
        offenders,
        isEmpty,
        reason: 'The Weekend Getaway window follows the buyer\'s own timezone. '
            'Copy may name the hours (Fri 19:00 – Sun 19:00); it may not '
            'anchor them to a European zone.\n${offenders.join('\n')}',
      );
    });
  });
}
