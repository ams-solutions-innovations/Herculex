import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_import/domain/replace_review.dart';
import 'package:herculex/features/workout_import/presentation/replace_review_dialog.dart';

ImportedWorkout _workout(String title, DateTime start) => ImportedWorkout(
  title: title,
  startedAt: start,
  endedAt: start.add(const Duration(minutes: 52)),
  exercises: const [
    ImportedExercise(
      title: 'Bench Press (Barbell)',
      sets: [ImportedSet(weightKg: 80, reps: 5), ImportedSet(weightKg: 80)],
    ),
    ImportedExercise(title: 'Pull Up', sets: [ImportedSet(reps: 8)]),
  ],
);

ReplacePair _pair(int id, String title, DateTime start) => ReplacePair(
  summary: HealthSummary(
    sessionId: id,
    title: 'Strength training',
    startedAt: start,
    endedAt: start.add(const Duration(minutes: 50)),
    caloriesKcal: 320,
  ),
  replacement: _workout(title, start),
);

void main() {
  final pairs = [
    _pair(1, 'Push', DateTime(2026, 11, 2, 18, 32)),
    _pair(2, 'Legs', DateTime(2026, 11, 4, 18, 5)),
    _pair(3, 'Pull', DateTime(2026, 11, 6, 7)),
  ];

  /// What the review returned, once it has been dismissed.
  ({Map<int, ReplaceChoice>? value, bool done}) outcome = (
    value: null,
    done: false,
  );

  /// Opens the review from a button and records what it returns.
  Future<void> open(
    WidgetTester tester, {
    bool disableAnimations = false,
  }) async {
    outcome = (value: null, done: false);
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The dialog sits above the app's home, so Reduce Motion has to come
    // from the platform, as it does on a phone.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: disableAnimations);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async {
                final value = await showReplaceReview(context, pairs);
                outcome = (value: value, done: true);
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> swipe(WidgetTester tester, double dx) async {
    await tester.drag(find.byType(PageView), Offset(dx, 0));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the Health entry and its replacement on one page', (
    tester,
  ) async {
    await open(tester);

    expect(find.text('1 of 3'), findsOneWidget);
    expect(find.text('In Apple Health'), findsOneWidget);
    expect(find.text('Strength training'), findsOneWidget);
    expect(find.textContaining('320 kcal'), findsOneWidget);
    expect(find.text('Replaced by the Hevy workout'), findsOneWidget);
    expect(find.text('Push'), findsOneWidget);
    expect(find.textContaining('2 exercises · 3 sets'), findsOneWidget);
    expect(find.textContaining('Bench Press (Barbell)'), findsOneWidget);
  });

  testWidgets('swipes left to the next pair and right to go back', (
    tester,
  ) async {
    await open(tester);

    await swipe(tester, -600);
    expect(find.text('2 of 3'), findsOneWidget);
    expect(find.text('Legs'), findsOneWidget);

    await swipe(tester, 600);
    expect(find.text('1 of 3'), findsOneWidget);
    expect(find.text('Push'), findsOneWidget);
  });

  testWidgets('a choice moves on to the next pair by itself', (tester) async {
    await open(tester);

    await tester.tap(find.text('Keep both'));
    await tester.pumpAndSettle();

    expect(find.text('2 of 3'), findsOneWidget);
  });

  testWidgets('with reduced motion the next page appears without a slide', (
    tester,
  ) async {
    await open(tester, disableAnimations: true);

    await tester.tap(find.text('Skip'));
    await tester.pump();

    expect(find.text('2 of 3'), findsOneWidget);
  });

  testWidgets('finishing returns every choice, undecided ones as Replace', (
    tester,
  ) async {
    await open(tester);

    await tester.tap(find.text('Keep both'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('3 of 3'), findsOneWidget);
    expect(
      find.text('1 replace · 1 keep both · 1 skip'),
      findsOneWidget,
      reason: 'the footer counts what Finish will do',
    );

    await tester.tap(find.text('Finish review'));
    await tester.pumpAndSettle();

    expect(outcome.done, isTrue);
    expect(outcome.value, {
      1: ReplaceChoice.keepBoth,
      2: ReplaceChoice.skip,
      3: ReplaceChoice.replace,
    });
  });

  testWidgets('nothing is returned until Finish is pressed', (tester) async {
    await open(tester);

    await tester.tap(find.text('Keep both'));
    await tester.pumpAndSettle();

    expect(outcome.done, isFalse);
  });

  testWidgets('closing the review returns null, so nothing is imported', (
    tester,
  ) async {
    await open(tester);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect(outcome.done, isTrue);
    expect(outcome.value, isNull);
  });
}
