import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/domain/muscle_load_map.dart';
import 'package:herculex/features/analytics/domain/muscle_recovery_v3.dart';
import 'package:herculex/features/analytics/presentation/widgets/body_map_geometry.dart';
import 'package:herculex/features/analytics/presentation/widgets/muscle_body_map.dart';
import 'package:herculex/features/analytics/presentation/widgets/muscle_load_card.dart';

const _week = [
  MuscleGroupRecovery(muscle: 'Chest', recoveryScore: 35, weeklySets: 18),
  MuscleGroupRecovery(muscle: 'Quads', recoveryScore: 20, weeklySets: 26),
  MuscleGroupRecovery(muscle: 'Lats', recoveryScore: 45, weeklySets: 14),
  MuscleGroupRecovery(muscle: 'Biceps', recoveryScore: 85, weeklySets: 1),
  MuscleGroupRecovery(muscle: 'Calves', recoveryScore: 100, weeklySets: 0),
];

void main() {
  group('MuscleLoadMap', () {
    test('covers every tracked muscle, untrained ones at zero', () {
      final map = MuscleLoadMap.compute(_week, MuscleMapMetric.load);
      expect(map.keys, unorderedEquals(MuscleRecoveryV3.groups));
      expect(map['Calves']!.isTrained, isFalse);
      expect(map['Glutes']!.intensity, 0);
    });

    test('load scales with weekly sets, capped, never invisible', () {
      final map = MuscleLoadMap.compute(_week, MuscleMapMetric.load);
      expect(map['Chest']!.intensity, closeTo(18 / 20, 1e-9));
      expect(map['Quads']!.intensity, 1);
      expect(map['Biceps']!.intensity, MuscleLoadMap.minVisibleIntensity);
    });

    test('fatigue reads the distance from recovered', () {
      final map = MuscleLoadMap.compute(_week, MuscleMapMetric.fatigue);
      expect(map['Quads']!.value, 80);
      expect(map['Quads']!.intensity, closeTo(0.8, 1e-9));
      expect(map['Calves']!.isTrained, isFalse);
    });

    test('ranked puts the most loaded first and skips untrained', () {
      final ranked = MuscleLoadMap.ranked(
        MuscleLoadMap.compute(_week, MuscleMapMetric.load),
      );
      expect(ranked.map((m) => m.muscle), ['Quads', 'Chest', 'Lats', 'Biceps']);
    });

    test('describe', () {
      MuscleLoad load(double v) =>
          MuscleLoad(muscle: 'Chest', value: v, intensity: v > 0 ? 0.5 : 0);
      expect(MuscleLoadMap.describe(load(0), MuscleMapMetric.load), 'No sets');
      expect(MuscleLoadMap.describe(load(1), MuscleMapMetric.load), '1 set');
      expect(MuscleLoadMap.describe(load(12), MuscleMapMetric.load), '12 sets');
      expect(
        MuscleLoadMap.describe(load(3.46), MuscleMapMetric.load),
        '3.5 sets',
      );
      expect(MuscleLoadMap.describe(load(0.96), MuscleMapMetric.load), '1 set');
      expect(
        MuscleLoadMap.describe(load(0), MuscleMapMetric.fatigue),
        'Recovered',
      );
      expect(
        MuscleLoadMap.describe(load(64.4), MuscleMapMetric.fatigue),
        '64% fatigued',
      );
    });
  });

  group('MuscleBodyMap.muscleAt', () {
    const width = MuscleBodyMap.mapWidth; // one pixel per figure unit
    const backOffset = BodyMapGeometry.figureWidth + MuscleBodyMap.gap;

    test('finds muscles on both figures, mirrored sides included', () {
      expect(MuscleBodyMap.muscleAt(const Offset(43, 47), width), 'Chest');
      expect(MuscleBodyMap.muscleAt(const Offset(57, 47), width), 'Chest');
      expect(MuscleBodyMap.muscleAt(const Offset(42, 135), width), 'Quads');
      expect(
        MuscleBodyMap.muscleAt(const Offset(backOffset + 40, 65), width),
        'Lats',
      );
      expect(
        MuscleBodyMap.muscleAt(const Offset(backOffset + 43, 110), width),
        'Glutes',
      );
    });

    test('scales with the laid-out width', () {
      expect(MuscleBodyMap.muscleAt(const Offset(86, 94), width * 2), 'Chest');
    });

    test('misses outside the muscles', () {
      expect(MuscleBodyMap.muscleAt(const Offset(4, 4), width), isNull);
      expect(MuscleBodyMap.muscleAt(const Offset(50, 14), width), isNull);
      expect(MuscleBodyMap.muscleAt(const Offset(109, 60), width), isNull);
    });
  });

  group('MuscleLoadCard', () {
    Future<void> pumpCard(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1170, 3000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [recoveryV3Provider.overrideWith((ref) async => _week)],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const Scaffold(
              body: SingleChildScrollView(child: MuscleLoadCard()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('lists the most loaded muscles', (tester) async {
      await pumpCard(tester);
      expect(find.text('MOST LOADED'), findsOneWidget);
      expect(find.text('Quads'), findsOneWidget);
      expect(find.text('26 sets'), findsOneWidget);
      expect(find.text('Chest'), findsOneWidget);
      expect(find.text('Lats'), findsOneWidget);
      expect(find.text('Biceps'), findsNothing, reason: 'top three only');
    });

    testWidgets('tapping a muscle on the figure selects it', (tester) async {
      await pumpCard(tester);
      final map = find.byType(MuscleBodyMap);
      final scale = tester.getSize(map).width / MuscleBodyMap.mapWidth;
      await tester.tapAt(tester.getTopLeft(map) + const Offset(30, 64) * scale);
      await tester.pump();

      expect(find.text('SELECTED'), findsOneWidget);
      expect(find.text('Biceps'), findsOneWidget);
      expect(find.text('1 set'), findsOneWidget);

      await tester.tap(find.text('Show top'));
      await tester.pump();
      expect(find.text('MOST LOADED'), findsOneWidget);
      expect(find.text('Biceps'), findsNothing);
    });

    testWidgets('fatigue tab ranks by distance from recovered', (tester) async {
      await pumpCard(tester);
      await tester.tap(find.text('Fatigue now'));
      await tester.pump();
      expect(find.text('MOST FATIGUED'), findsOneWidget);
      expect(find.text('80% fatigued'), findsOneWidget);
    });
  });
}
