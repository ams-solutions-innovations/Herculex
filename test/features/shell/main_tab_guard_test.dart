import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/shell/main_tab.dart';

/// Tab positions are only written as `MainTab.x.index`. A literal keeps
/// compiling when a tab is inserted and quietly opens the wrong screen.
void main() {
  test('no tab is named by its number', () {
    final literal = RegExp(
      // `.state = 2`, `) != 0` and `showTab(2)`, however they are wrapped.
      r'mainTabIndexProvider(\.notifier)?\s*,?\s*\)\s*(\.\s*state\s*)?'
      r'([!=]?=)\s*\d'
      r'|\bshowTab\(\s*\d',
    );
    final hits = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final name = file.uri.pathSegments.last;
      if (name.startsWith('._')) continue;
      final source = file.readAsStringSync();
      for (final match in literal.allMatches(source)) {
        final line = '\n'.allMatches(source.substring(0, match.start)).length;
        hits.add('${file.path}:${line + 1}');
      }
    }
    // The shell also holds the number in a local `index`.
    final shell = File('lib/features/shell/main_scaffold.dart');
    hits.addAll(
      RegExp(r'\bindex\s*[!=]=\s*\d')
          .allMatches(shell.readAsStringSync())
          .map((m) => '${shell.path}: ${m[0]}'),
    );
    expect(hits, isEmpty);
  });

  // The Android widgets send these numbers, and a widget already on a home
  // screen keeps sending them after an update, so they never move.
  test('a home-screen widget number opens the tab it was made for', () {
    expect(MainTab.fromWidgetArg('0'), MainTab.home);
    expect(MainTab.fromWidgetArg('1'), MainTab.food);
    expect(MainTab.fromWidgetArg('2'), MainTab.train);
    expect(MainTab.fromWidgetArg('3'), MainTab.you);
    expect(MainTab.fromWidgetArg(null), MainTab.home);
    expect(MainTab.fromWidgetArg('9'), MainTab.home);
  });
}
