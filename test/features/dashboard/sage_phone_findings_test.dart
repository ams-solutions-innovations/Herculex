import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_widgets.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/micro_workouts_repository.dart';

import '../../support/card_harness.dart';

const _bigDay = LiveMacrosGrid(
  totals: DailyTotals(kcal: 10250, proteinG: 80, carbsG: 100, fatG: 40),
  targets: MacroTargets(kcal: 12000, proteinG: 160, carbsG: 220, fatG: 70),
);

MicroWorkoutStatus _mini(int id, String name, int done) => MicroWorkoutStatus(
  MicroWorkoutData(
    id: id,
    name: name,
    exerciseId: id,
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

const _longName = '20 Bulgarian split squats with a slow lowering';

/// The colour of the box [text] sits on.
Color _under(WidgetTester t, String text) =>
    (t
                .widgetList<Container>(
                  find.ancestor(
                    of: find.text(text),
                    matching: find.byType(Container),
                  ),
                )
                .first
                .decoration!
            as BoxDecoration)
        .color!;

Color _ink(WidgetTester t, String text) =>
    t.widget<Text>(find.text(text)).style!.color!;

void main() {
  group('mini workout rows', () {
    final list = _minis([_mini(1, 'Open one', 1), _mini(2, 'Done one', 3)]);
    const empty = 'No mini workouts for today';

    testWidgets('sit light on the tile at night', (t) async {
      final hx = paletteOf(HxDesign.sage, Brightness.dark);
      final tile = HxBlocks.night.training;
      await pumpCard(
        t,
        const MiniWorkoutsCard(),
        overrides: list,
        brightness: Brightness.dark,
      );
      for (final name in ['Open one', 'Done one']) {
        final fill = _under(t, name);
        expect(
          fill.computeLuminance(),
          greaterThan(tile.computeLuminance()),
          reason: name,
        );
        expect(fill, isNot(hx.surfaceContainerLowest), reason: name);
        expect(fill.a, 1.0, reason: name);
        expect(
          contrastOf(_ink(t, name), fill),
          greaterThanOrEqualTo(4.5),
          reason: name,
        );
      }
      for (final (name, line) in [
        ('Open one', '20 reps/round • 1/3'),
        ('Done one', '20 reps/round • 3/3'),
      ]) {
        expect(
          contrastOf(_ink(t, line), _under(t, name)),
          greaterThanOrEqualTo(4.5),
          reason: line,
        );
      }

      await pumpCard(
        t,
        const MiniWorkoutsCard(),
        overrides: _minis([]),
        brightness: Brightness.dark,
      );
      expect(
        _under(t, empty).computeLuminance(),
        greaterThan(tile.computeLuminance()),
      );
      expect(
        contrastOf(_ink(t, empty), _under(t, empty)),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('stay white by day', (t) async {
      await pumpCard(t, const MiniWorkoutsCard(), overrides: list);
      expect(
        _under(t, 'Open one'),
        paletteOf(HxDesign.sage, Brightness.light).surfaceContainerLowest,
      );
    });

    testWidgets('wrap a long name in Sage, narrow phone', (t) async {
      await pumpCard(
        t,
        const MiniWorkoutsCard(),
        overrides: _minis([_mini(1, _longName, 1)]),
        width: 312,
      );
      expect(t.widget<Text>(find.text(_longName)).maxLines, 2);
      expect(t.takeException(), isNull);
    });
  });

  group('the calorie target', () {
    // Home is 390 or 360 px wide with 24 px of padding on each side.
    for (final width in [342.0, 312.0]) {
      for (final scale in [1.0, 1.3]) {
        for (final b in Brightness.values) {
          testWidgets('shows whole in Sage, $width px, $scale, $b', (t) async {
            await pumpCard(
              t,
              _bigDay,
              brightness: b,
              width: width,
              textScale: scale,
            );
            final p = t.renderObject<RenderParagraph>(find.text('/ 12000'));
            expect(p.didExceedMaxLines, isFalse);
            expect(t.takeException(), isNull);
          });
        }
      }
    }

    testWidgets('keeps its unit in Standard', (t) async {
      await pumpCard(t, _bigDay, design: HxDesign.standard);
      expect(find.text('/ 12000 kcal'), findsOneWidget);
    });
  });
}
