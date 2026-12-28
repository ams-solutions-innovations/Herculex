import 'dart:convert';

import 'package:drift/drift.dart' hide isNull;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/application/workout_heart_provider.dart';
import 'package:herculex/features/workouts/data/workout_heart_repository.dart';
import 'package:herculex/features/workouts/domain/workout_heart_summary.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_heart_card.dart';

import '../../support/card_harness.dart';
import '../../support/test_database.dart';

void main() {
  const heart = WorkoutHeartSummary(
    average: 126,
    highest: 153,
    samples: [
      (second: 0, bpm: 98),
      (second: 60, bpm: 153),
      (second: 120, bpm: 119),
    ],
  );
  const graph = Key('workout-heart-graph');

  Future<void> pump(
    WidgetTester tester,
    WorkoutHeartSummary? summary, {
    HxDesign design = HxDesign.sage,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) => pumpCard(
    tester,
    const WorkoutHeartCard(sessionId: 1, padding: EdgeInsets.only(top: 16)),
    design: design,
    size: size,
    textScale: textScale,
    overrides: [
      workoutHeartProvider(1).overrideWith((ref) => Stream.value(summary)),
    ],
  );

  testWidgets('shows average, highest and the graph', (tester) async {
    await pump(tester, heart);

    expect(find.text('126'), findsOneWidget);
    expect(find.text('average'), findsOneWidget);
    expect(find.text('153'), findsOneWidget);
    expect(find.text('highest'), findsOneWidget);
    expect(find.byKey(graph), findsOneWidget);
  });

  testWidgets('takes no space without heart rate', (tester) async {
    await pump(tester, null);

    expect(tester.getSize(find.byType(WorkoutHeartCard)).height, 0);
    expect(find.byKey(graph), findsNothing);
  });

  testWidgets('shows the numbers alone when there is nothing to draw', (
    tester,
  ) async {
    await pump(tester, const WorkoutHeartSummary(average: 126, highest: 153));

    expect(find.text('126'), findsOneWidget);
    expect(find.byKey(graph), findsNothing);
  });

  for (final design in HxDesign.values) {
    testWidgets('fits a narrow phone with large text in ${design.name}', (
      tester,
    ) async {
      await pump(
        tester,
        heart,
        design: design,
        size: const Size(320, 700),
        textScale: 1.3,
      );

      expect(tester.takeException(), isNull);
      expect(find.text('highest'), findsOneWidget);
    });
  }

  testWidgets('appears when the watch delivers after the result is open', (
    tester,
  ) async {
    final db = (await tester.runAsync(openTestDatabase))!;
    addTearDown(() => tester.runAsync(db.close));
    await pumpCard(
      tester,
      const WorkoutHeartCard(sessionId: 7),
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    expect(find.text('153'), findsNothing);

    await tester.runAsync(() async {
      await db.customStatement(
        'INSERT INTO apple_watch_sessions (entity_id, revision, terminal, payload_json, session_id) '
        'VALUES (?, ?, ?, ?, ?)',
        [
          'watch-1',
          2,
          1,
          jsonEncode({
            'payload': {
              'heartRate': {'average': 126, 'highest': 153, 'samples': []},
            },
          }),
          7,
        ],
      );
      db.notifyUpdates({const TableUpdate(WorkoutHeartRepository.table)});
    });
    // The update and the read it starts hop between the test's two clocks.
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(find.text('153'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
