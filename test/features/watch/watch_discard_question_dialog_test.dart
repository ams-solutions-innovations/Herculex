import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workouts/application/watch_discard_providers.dart';
import 'package:herculex/features/workouts/data/watch_discard_questions.dart';
import 'package:herculex/features/workouts/presentation/dialogs/watch_discard_question_dialog.dart';

const _question = WatchDiscardQuestion(
  entityId: 'w1',
  workoutName: 'Push A',
  event: {},
);

void main() {
  final answers = <String>[];
  setUp(answers.clear);

  Future<void> pump(WidgetTester tester) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          watchDiscardQuestionsProvider.overrideWith(
            (ref) => Stream.value(const [_question]),
          ),
          watchDiscardAnswerProvider.overrideWithValue((question, keep) async {
            answers.add('${question.entityId}:${keep ? 'keep' : 'discard'}');
            return true;
          }),
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          builder: (context, child) =>
              WatchDiscardQuestionHost(navigatorKey: navigator, child: child!),
          home: const Scaffold(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('asks by name, once, and keeps on Keep it', (tester) async {
    await pump(tester);

    expect(
      find.text(
        'Push A was finished on your watch, but you discarded it on the phone.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Keep it'));
    await tester.pumpAndSettle();

    expect(answers, ['w1:keep']);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('Discard it answers discard', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Discard it'));
    await tester.pumpAndSettle();

    expect(answers, ['w1:discard']);
  });

  testWidgets('a tap outside does not answer for the person', (tester) async {
    await pump(tester);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(answers, isEmpty);
  });
}
