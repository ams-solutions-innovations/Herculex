import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_calls_card.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/domain/coach_plain_words.dart';

/// Words a card must not use. They belong behind "Why?", explained.
final _jargon = RegExp(
  r'\b(rpe|cns|deload|glycogen|cortisol|intracellular|extracellular|'
  r'hypertrophy|tonnage|deficit|surplus|compounds?|isolations?|regeneration|'
  r'readiness|neural|catabolism|creatine saturation|e?1rm|hercul)\b',
  caseSensitive: false,
);

void main() {
  final rules =
      (jsonDecode(File('assets/data/hercul_rules.json').readAsStringSync())
              as List)
          .cast<Map<String, dynamic>>();

  test('every rule has plain words, and every plain word a rule', () {
    expect(coachPlainWords.keys.toSet(), {
      for (final rule in rules) rule['id'] as String,
    });
  });

  test('the words are short and free of gym terms', () {
    coachPlainWords.forEach((id, words) {
      expect(words.headline.length, lessThanOrEqualTo(40), reason: id);
      expect(words.body.length, lessThanOrEqualTo(125), reason: id);
      expect(words.headline, isNot(contains(_jargon)), reason: id);
      expect(words.body, isNot(contains(_jargon)), reason: id);
    });
  });

  test('the terms in a message are explained', () {
    final terms = coachTermsIn('Train smart at RPE 7. No deload in sight.');
    expect(terms, hasLength(2));
    expect(terms.first, contains('three more reps'));
    expect(coachTermsIn('Go to bed early.'), isEmpty);
  });

  testWidgets('a card shows the message only after "Why?"', (tester) async {
    const detail = 'Regeneration score is 30%. Train smart at RPE 7.';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: BriefCallsList(
              calls: [
                CoachItem(
                  id: 'hercul:x',
                  domain: CoachDomain.training,
                  kind: CoachKind.warning,
                  priority: 88,
                  certainty: CoachCertainty.measured,
                  headline: 'Take it easy today',
                  body: "Your body hasn't recovered yet.",
                  detail: detail,
                  cooldownKey: 'hercul:x',
                  action: CoachOpenRoute('See recovery', '/recovery'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Take it easy today'), findsOneWidget);
    expect(find.text('See recovery'), findsOneWidget);
    expect(find.text(detail), findsNothing);

    await tester.tap(find.text('Why?'));
    await tester.pump();
    expect(find.text(detail), findsOneWidget);
    expect(find.textContaining('RPE is how hard a set feels'), findsOneWidget);

    await tester.tap(find.text('Less'));
    await tester.pump();
    expect(find.text(detail), findsNothing);
  });
}
