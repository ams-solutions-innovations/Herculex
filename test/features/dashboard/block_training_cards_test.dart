import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/data/analytics_repository.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/domain/calendar_day_summary.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_widgets.dart';
import 'package:herculex/features/dashboard/presentation/widgets/calendar_day_details.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/micro_workouts_repository.dart';
import 'package:herculex/features/workouts/data/scheduled_workout_service.dart';

import '../../support/card_harness.dart';
import '../../support/fake_clock.dart';
import '../../support/home_fixtures.dart' show workout;

final _clock = clockProvider.overrideWithValue(
  FakeClock(DateTime(2026, 12, 19, 9)),
);

List<Override> _plan(Stream<TodaysScheduledWorkout?> Function() plan) => [
  _clock,
  nextScheduledWorkoutProvider.overrideWith((ref) => plan()),
];

final _launchers = <String, List<Override>>{
  'planned': _plan(() => Stream.value(workout('Legs'))),
  'done': _plan(
    () => Stream.value(workout('Legs', status: ScheduleStatus.done)),
  ),
  'empty': _plan(() => Stream.value(null)),
  'loading': _plan(() => StreamController<TodaysScheduledWorkout?>().stream),
  'error': _plan(() => Stream.error(StateError('none'))),
};

final _prs = [
  topOneRmsProvider.overrideWith(
    (ref) async => const [
      OneRmProjection(
        exerciseId: 1,
        exerciseName: 'Barbell Bench Press',
        estimatedOneRmKg: 102,
      ),
      OneRmProjection(
        exerciseId: 2,
        exerciseName: 'Squat',
        estimatedOneRmKg: 140,
      ),
    ],
  ),
];

MicroWorkoutStatus _mini(int done) => MicroWorkoutStatus(
  MicroWorkoutData(
    id: 1,
    name: '20 Push-ups',
    exerciseId: 1,
    targetReps: 20,
    timesPerDay: 3,
    active: true,
    createdAt: DateTime(2026, 12),
  ),
  done,
);

List<Override> _minis(List<MicroWorkoutStatus> list) => [
  microWorkoutsRepositoryProvider.overrideWith((ref) => _NoRepo()),
  microWorkoutsTodayProvider.overrideWith((ref) => Stream.value(list)),
];

class _NoRepo extends Fake implements MicroWorkoutsRepository {}

final Finder _card = find.byType(HxCard);

Color? _dot(WidgetTester t) => boxFills(t, find.byType(CalendarMarkDot)).single;

void main() {
  for (final b in Brightness.values) {
    final blocks = b == Brightness.dark ? HxBlocks.night : HxBlocks.day;
    final hx = paletteOf(HxDesign.sage, b);

    for (final MapEntry(key: state, value: overrides) in _launchers.entries) {
      testWidgets('launcher ($state) wears the training tile, $b', (t) async {
        const card = SmartWorkoutLauncherCard();
        await pumpCard(t, card, overrides: overrides, brightness: b);
        expect(wears(t, _card, blocks.training), isTrue);
        expect(
          dimTexts(
            t,
            _card,
            blocks.training,
            // The button's own ink, and the debug-only error detail.
            skip: {'Start Legs?', 'Bad state: none'},
          ),
          isEmpty,
        );
        await pumpCard(
          t,
          card,
          overrides: overrides,
          brightness: b,
          design: HxDesign.standard,
        );
        expect(t.widget<HxCard>(_card).fill, isNull);
        expect(find.byType(HxDoodle), findsNothing);
      });
    }

    testWidgets('PRs wear the training tile, values in ink, $b', (t) async {
      for (final width in [halfCardWidth, 312.0]) {
        await pumpCard(
          t,
          const LatestPrsCard(),
          overrides: _prs,
          brightness: b,
          width: width,
        );
        expect(wears(t, _card, blocks.training), isTrue);
        expect(find.byType(HxDoodle), findsOneWidget);
        expect(
          t.widget<Text>(find.textContaining('140')).style!.color,
          hx.onSurface,
        );
      }
      await pumpCard(
        t,
        const LatestPrsCard(),
        overrides: _prs,
        brightness: b,
        design: HxDesign.standard,
      );
      expect(t.widget<HxCard>(_card).fill, isNull);
      expect(find.byIcon(Icons.emoji_events_outlined), findsOneWidget);
    });

    testWidgets('mini workouts wear the training tile, $b', (t) async {
      for (final list in [
        [_mini(1)],
        [_mini(3)],
        <MicroWorkoutStatus>[],
      ]) {
        await pumpCard(
          t,
          const MiniWorkoutsCard(),
          overrides: _minis(list),
          brightness: b,
        );
        expect(wears(t, _card, blocks.training), isTrue);
        expect(find.byType(HxDoodle), findsOneWidget);
      }
      // The open row sits on card colour, not on a wash.
      await pumpCard(
        t,
        const MiniWorkoutsCard(),
        overrides: _minis([_mini(1)]),
        brightness: b,
      );
      expect(
        boxFills(t, _card),
        contains(
          b == Brightness.dark
              ? Color.alphaBlend(
                  hx.onSurface.withValues(alpha: 0.10),
                  blocks.training,
                )
              : hx.surfaceContainer,
        ),
      );
      expect(
        contrastOf(
          t.widget<Text>(find.text('1/3 Done')).style!.color!,
          blocks.training,
        ),
        greaterThanOrEqualTo(4.5),
      );
      await pumpCard(
        t,
        const MiniWorkoutsCard(),
        overrides: _minis([_mini(3)]),
        brightness: b,
        design: HxDesign.standard,
      );
      expect(t.widget<HxCard>(_card).fill, isNull);
      expect(
        t.widget<Text>(find.text('3/3 Done')).style!.color,
        const Color(0xFF10B981),
      );
    });

    testWidgets('a done calendar day dot, $b', (t) async {
      const dot = CalendarMarkDot(CalendarDayMark.done);
      await pumpCard(t, dot, brightness: b);
      expect(_dot(t), hx.success);
      await pumpCard(t, dot, brightness: b, design: HxDesign.standard);
      expect(_dot(t), const Color(0xFF34C759));
    });
  }

  testWidgets('training cards fit their slots', (t) async {
    for (final (card, overrides, widths) in [
      (const SmartWorkoutLauncherCard(), _launchers['planned']!, [312.0]),
      (const LatestPrsCard(), _prs, [halfCardWidth, 312.0]),
      (const MiniWorkoutsCard(), _minis([_mini(1)]), [312.0]),
    ]) {
      for (final width in widths) {
        for (final height in [null, 184.0]) {
          await pumpCard(
            t,
            card,
            overrides: overrides,
            width: width,
            height: height,
          );
          expect(
            t.takeException(),
            isNull,
            reason: '${card.runtimeType} $width x $height',
          );
        }
      }
    }
    await pumpCard(
      t,
      const LatestPrsCard(),
      overrides: _prs,
      width: halfCardWidth,
      textScale: 2,
    );
    expect(t.takeException(), isNull);
  });
}
