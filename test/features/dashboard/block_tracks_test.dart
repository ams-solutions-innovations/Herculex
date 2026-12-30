import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_widgets.dart';
import 'package:herculex/features/dashboard/presentation/widgets/fasting_timer_card.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';
import 'package:herculex/features/supplements/application/supplement_providers.dart';
import 'package:herculex/features/supplements/domain/supplement.dart';
import 'package:herculex/features/supplements/domain/supplement_habit_stats.dart';
import 'package:herculex/features/supplements/presentation/supplement_tracker_widget.dart';

import '../../support/card_harness.dart';
import '../../support/fake_clock.dart';
import '../../support/home_fixtures.dart' show workout;

const _macros = SizedBox(
  width: 312,
  child: LiveMacrosGrid(
    totals: DailyTotals(kcal: 1200, proteinG: 80, carbsG: 100, fatG: 40),
    targets: MacroTargets(kcal: 2200, proteinG: 160, carbsG: 220, fatG: 70),
  ),
);

final _fast = [
  activeFastingSessionProvider.overrideWith(
    (ref) => Stream.value(
      FastingSessionData(
        id: 1,
        startedAt: DateTime(2026, 12, 19, 20),
        targetSeconds: 16 * 3600,
        completed: false,
      ),
    ),
  ),
  fastingTimerTickerProvider.overrideWith(
    (ref) => Stream.value(const Duration(hours: 5)),
  ),
  currentFastingStageProvider.overrideWith((ref) => null),
  nextScheduledFastProvider.overrideWith((ref) => null),
];

final _supplements = [
  supplementDayStateProvider.overrideWith(
    (ref) => const AsyncData(
      SupplementDayState(
        supplements: [Supplement(id: 'c', name: 'Creatine')],
        takenIds: {},
      ),
    ),
  ),
  supplementHabitStatsProvider.overrideWith(
    (ref) => SupplementHabitStats.empty,
  ),
];

final _plan = [
  clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 19, 9))),
  nextScheduledWorkoutProvider.overrideWith(
    (ref) => Stream.value(workout('Legs')),
  ),
];

/// The colour of the first outlined button's border as built.
Color _outline(WidgetTester t) {
  final button = t.widget<Material>(
    find
        .descendant(
          of: find.bySubtype<OutlinedButton>(),
          matching: find.byType(Material),
        )
        .first,
  );
  return (button.shape! as OutlinedBorder).side.color;
}

void main() {
  for (final b in Brightness.values) {
    for (final design in HxDesign.values) {
      // Every Simplified design tints its tiles.
      final sage = design.isSimplified;
      final hx = paletteOf(design, b);
      final track = hx.onSurface.withValues(alpha: 0.12);

      testWidgets('bar tracks, ${design.name} $b', (t) async {
        Future<Set<Color?>> bars(Widget card, List<Override> overrides) async {
          await pumpCard(
            t,
            card,
            overrides: overrides,
            brightness: b,
            design: design,
          );
          return {
            for (final bar in t.widgetList<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            ))
              bar.backgroundColor,
          };
        }

        final want = sage ? track : hx.surfaceVariant;
        expect(await bars(_macros, const []), {want});
        expect(await bars(const SupplementTrackerWidget(), _supplements), {
          want,
        });
      });

      testWidgets('fasting ring track, ${design.name} $b', (t) async {
        await pumpCard(
          t,
          const FastingTimerWidget(),
          overrides: _fast,
          brightness: b,
          design: design,
        );
        expect(
          t
              .widget<CircularProgressIndicator>(
                find.byType(CircularProgressIndicator),
              )
              .backgroundColor,
          sage ? track : hx.surfaceVariant,
        );
      });

      testWidgets('View and Search outlines, ${design.name} $b', (t) async {
        for (final (card, overrides) in <(Widget, List<Override>)>[
          (const SmartWorkoutLauncherCard(), _plan),
          (const QuickScanWidget(), const []),
        ]) {
          await pumpCard(
            t,
            card,
            overrides: overrides,
            brightness: b,
            design: design,
          );
          if (sage) {
            expect(_outline(t), track, reason: '${card.runtimeType}');
          } else {
            expect(_outline(t), isNot(track), reason: '${card.runtimeType}');
          }
        }
      });
    }
  }
}
