import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workout_report/presentation/workout_effort_card.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late int sessionId;
  final clock = FakeClock(DateTime(2026, 12, 20, 18));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await openTestDatabase();
    sessionId = await WorkoutsRepository(db, clock).startSession();
  });

  tearDown(() => db.close());

  Future<int?> stored() async => (await (db.select(
    db.workoutSessions,
  )..where((t) => t.id.equals(sessionId))).getSingle()).sessionRpe;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }

  Future<void> open(WidgetTester tester, {bool reduceMotion = false}) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
        ],
        child: MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: WorkoutEffortCard(sessionId: sessionId),
              ),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }

  Offset segment(WidgetTester tester, int n) =>
      tester.getCenter(find.byKey(ValueKey('effort-segment-$n')));

  testWidgets('starts unrated and asks the question', (tester) async {
    await open(tester);
    expect(find.text('How hard was it?'), findsOneWidget);
    expect(find.text('Clear'), findsNothing);
    await close(tester);
  });

  testWidgets('tapping a segment rates the workout and shows the word', (
    tester,
  ) async {
    await open(tester);

    await tester.tapAt(segment(tester, 7));
    await settle(tester);

    expect(await stored(), 7);
    expect(find.text('7/10 · Hard'), findsOneWidget);
    await close(tester);
  });

  testWidgets('tapping the same segment again, or Clear, takes it back', (
    tester,
  ) async {
    await open(tester);
    await tester.tapAt(segment(tester, 4));
    await settle(tester);
    expect(await stored(), 4);

    await tester.tapAt(segment(tester, 4));
    await settle(tester);
    expect(await stored(), isNull);

    await tester.tapAt(segment(tester, 9));
    await settle(tester);
    await tester.tap(find.text('Clear'));
    await settle(tester);
    expect(await stored(), isNull);
    await close(tester);
  });

  testWidgets('dragging across the bar saves where the finger lifts', (
    tester,
  ) async {
    await open(tester);

    final gesture = await tester.startGesture(segment(tester, 2));
    await gesture.moveTo(segment(tester, 5));
    await gesture.moveTo(segment(tester, 8));
    await tester.pump();
    expect(find.text('8/10 · Hard'), findsOneWidget);
    await gesture.up();
    await settle(tester);

    expect(await stored(), 8);
    await close(tester);
  });

  testWidgets('Reduce Motion turns the segment animation off', (tester) async {
    await open(tester, reduceMotion: true);
    final segmentBox = tester.widget<AnimatedContainer>(
      find.byKey(const ValueKey('effort-segment-3')),
    );
    expect(segmentBox.duration, Duration.zero);
    await close(tester);
  });

  testWidgets('with motion allowed the segments animate', (tester) async {
    await open(tester);
    final segmentBox = tester.widget<AnimatedContainer>(
      find.byKey(const ValueKey('effort-segment-3')),
    );
    expect(segmentBox.duration, greaterThan(Duration.zero));
    await close(tester);
  });
}
