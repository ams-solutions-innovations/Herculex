import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_card.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/application/home_today_providers.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_today_tiles.dart';
import 'package:herculex/features/steps/application/steps_providers.dart';
import 'package:herculex/features/steps/domain/step_record.dart';

import '../../support/home_fixtures.dart';

List<Override> steps(int? count, {int goal = 10000}) => [
  todayStepsProvider.overrideWith(
    (ref) => Stream.value(
      count == null
          ? null
          : StepRecord(
              dateIso: '2026-12-19',
              stepCount: count,
              goal: goal,
              distanceKm: 4,
              activeKcal: 200,
              activeMinutes: 40,
            ),
    ),
  ),
  stepGoalProvider.overrideWith((ref) => goal),
];

Future<List<HomeTile>> tilesFor(ProviderContainer c) async {
  c.listen(homeTilesProvider, (_, _) {});
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
  return c.read(homeTilesProvider);
}

const _sample = [
  HomeTile(
    doodle: HxDoodleId.sleep,
    label: 'SLEEP',
    value: '7h 30',
    hint: 'last night',
    target: HomeGreetingTarget.sleep,
  ),
  HomeTile(
    doodle: HxDoodleId.squatDay,
    label: 'TRAINING',
    value: 'Upper body hypertrophy',
    hint: 'today',
    target: HomeGreetingTarget.workouts,
  ),
  HomeTile(
    doodle: HxDoodleId.meals,
    label: 'FOOD',
    value: '1,160',
    hint: 'kcal left',
    target: HomeGreetingTarget.nutrition,
  ),
  HomeTile(
    doodle: HxDoodleId.steps,
    label: 'STEPS',
    value: '6,420',
    hint: 'of 10,000',
    target: HomeGreetingTarget.steps,
  ),
];

Future<void> pumpTiles(
  WidgetTester t, {
  required ValueChanged<HomeGreetingTarget> onTap,
  double width = 390,
  double textScale = 1,
}) async {
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.buildTheme(
        Brightness.light,
        AppColorTheme.classicBlue,
        HxDesign.sage,
      ),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(
          c,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: w!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: SingleChildScrollView(
              child: HomeTodayTiles(tiles: _sample, onTap: onTap),
            ),
          ),
        ),
      ),
    ),
  );
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await t.pump();
}

void main() {
  final now = DateTime(2026, 12, 19, 9);

  test('tiles with no data invite instead of showing zero', () async {
    final c = container(now: now, overrides: steps(null));
    final tiles = await tilesFor(c);
    expect(tiles.map((t) => t.value), [
      'Not logged',
      'Rest day',
      'Not logged',
      'Not synced',
    ]);
    expect(tiles.map((t) => t.target), [
      HomeGreetingTarget.sleep,
      HomeGreetingTarget.workouts,
      HomeGreetingTarget.nutrition,
      HomeGreetingTarget.steps,
    ]);
    for (final t in tiles) {
      for (final s in [t.label, t.value, t.hint]) {
        expect(s, isNot(contains('0')), reason: s);
        expect(s, isNot(contains('NaN')), reason: s);
      }
    }
  });

  test("tiles show today's numbers", () async {
    final c = container(
      now: now,
      overrides: [
        ...morning(),
        remainingCaloriesProvider.overrideWith(
          (ref) => const RemainingCalories(goal: 2000, food: 840, exercise: 0),
        ),
        ...steps(6420),
      ],
    );
    final tiles = await tilesFor(c);
    expect(tiles[0].value, '7h 30');
    expect(tiles[0].hint, 'last night');
    expect(tiles[1].value, 'Legs');
    expect(tiles[2].value, '1,160');
    expect(tiles[2].hint, 'kcal left');
    expect(tiles[3].value, '6,420');
    expect(tiles[3].hint, 'of 10,000');
  });

  test(
    'a finished workout reads Done, an overspent day reads Goal met',
    () async {
      final c = container(
        now: now,
        overrides: [
          ...morning(workouts: [workout('Legs', status: 'done')]),
          remainingCaloriesProvider.overrideWith(
            (ref) =>
                const RemainingCalories(goal: 2000, food: 2100, exercise: 0),
          ),
          ...steps(null),
        ],
      );
      final tiles = await tilesFor(c);
      expect(tiles[1].value, 'Done');
      expect(tiles[2].value, 'Goal met');
    },
  );

  testWidgets('each tile reports its target on tap', (t) async {
    final taps = <HomeGreetingTarget>[];
    await pumpTiles(t, onTap: taps.add);
    for (final label in ['SLEEP', 'TRAINING', 'FOOD', 'STEPS']) {
      await t.tap(find.text(label));
    }
    expect(taps, [
      HomeGreetingTarget.sleep,
      HomeGreetingTarget.workouts,
      HomeGreetingTarget.nutrition,
      HomeGreetingTarget.steps,
    ]);
  });

  testWidgets('each tile wears its area colour', (t) async {
    await pumpTiles(t, onTap: (_) {});
    expect(t.widgetList<HxCard>(find.byType(HxCard)).map((c) => c.fill), [
      HxBlocks.day.sleep,
      HxBlocks.day.training,
      HxBlocks.day.food,
      HxBlocks.day.body,
    ]);
  });

  testWidgets('fits a narrow box at large text', (t) async {
    await pumpTiles(t, onTap: (_) {}, width: 280, textScale: 2);
    expect(t.takeException(), isNull);
    for (final label in ['SLEEP', 'TRAINING', 'FOOD', 'STEPS']) {
      final card = find.ancestor(
        of: find.text(label),
        matching: find.byType(InkWell),
      );
      final r = t.getRect(card.first);
      expect(r.height, greaterThanOrEqualTo(44), reason: label);
      expect(r.right, lessThanOrEqualTo(280), reason: label);
    }
  });
}
