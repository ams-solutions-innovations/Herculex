import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/domain/muscle_recovery_v3.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_widgets.dart';
import 'package:herculex/features/dashboard/presentation/widgets/fasting_timer_card.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/health/application/cycle_providers.dart';
import 'package:herculex/features/health/domain/cycle_adjuster.dart';
import 'package:herculex/features/labs/presentation/labs_view.dart';
import 'package:herculex/features/supplements/application/supplement_providers.dart';
import 'package:herculex/features/supplements/domain/supplement.dart';
import 'package:herculex/features/supplements/domain/supplement_habit_stats.dart';
import 'package:herculex/features/supplements/presentation/supplement_tracker_widget.dart';

import '../../support/card_harness.dart';

final _recovery = [
  recoveryV3Provider.overrideWith(
    (ref) async => const [
      MuscleGroupRecovery(muscle: 'Quads', recoveryScore: 20, weeklySets: 12),
      MuscleGroupRecovery(muscle: 'Chest', recoveryScore: 50, weeklySets: 10),
      MuscleGroupRecovery(muscle: 'Back', recoveryScore: 90, weeklySets: 8),
    ],
  ),
];

List<Override> _fast({required bool active}) => [
  activeFastingSessionProvider.overrideWith(
    (ref) => Stream.value(
      active
          ? FastingSessionData(
              id: 1,
              startedAt: DateTime(2026, 12, 19, 20),
              targetSeconds: 16 * 3600,
              completed: false,
            )
          : null,
    ),
  ),
  fastingTimerTickerProvider.overrideWith(
    (ref) => Stream.value(const Duration(hours: 5)),
  ),
  currentFastingStageProvider.overrideWith(
    (ref) => const FastingStageData(
      hour: 4,
      stageName: 'Blood sugar falls',
      stageCategory: 'early',
      shortMessage: '',
    ),
  ),
  nextScheduledFastProvider.overrideWith((ref) => null),
];

List<Override> _cycle(CyclePhase phase) => [
  cycleAdjustmentProvider.overrideWith(
    (ref) async => CycleAdjustmentResult(
      phase: phase,
      volumeFactor: 1,
      statusLabel: 'Normal volume',
      trainingRecommendation: 'Train as planned.',
      nutritionRecommendation: '',
      dayOfCycle: 11,
      totalCycleDays: 28,
      daysUntilNextPeriod: 16,
    ),
  ),
];

List<Override> _supplements({required bool taken}) => [
  supplementDayStateProvider.overrideWith(
    (ref) => AsyncData(
      SupplementDayState(
        supplements: const [Supplement(id: 'c', name: 'Creatine')],
        takenIds: {if (taken) 'c'},
      ),
    ),
  ),
  supplementHabitStatsProvider.overrideWith(
    (ref) => SupplementHabitStats.empty,
  ),
];

/// (name, card, overrides, block)
final _cards = <(String, Widget, List<Override>, HxBlock)>[
  ('recovery', const RecoverySummaryCard(), _recovery, HxBlock.sleep),
  (
    'fasting, running',
    const FastingTimerWidget(),
    _fast(active: true),
    HxBlock.sand,
  ),
  (
    'fasting, idle',
    const FastingTimerWidget(),
    _fast(active: false),
    HxBlock.sand,
  ),
  for (final phase in CyclePhase.values)
    (
      'cycle, ${phase.name}',
      const CycleFocusCard(),
      _cycle(phase),
      HxBlock.sand,
    ),
  (
    'supplements, open',
    const SupplementTrackerWidget(),
    _supplements(taken: false),
    HxBlock.sand,
  ),
  (
    'supplements, done',
    const SupplementTrackerWidget(),
    _supplements(taken: true),
    HxBlock.sand,
  ),
  ('labs', const LabsEntryCard(), const [], HxBlock.sand),
];

/// The first box that is filled or washed: a card's own surface.
BoxDecoration _surface(WidgetTester t, Type card) => t
    .widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(card),
        matching: find.byType(DecoratedBox),
      ),
    )
    .map((b) => b.decoration)
    .whereType<BoxDecoration>()
    .first;

List<Color?> _barColours(WidgetTester t) => [
  for (final b in t.widgetList<LinearProgressIndicator>(
    find.byType(LinearProgressIndicator),
  ))
    b.valueColor?.value,
];

void main() {
  for (final b in Brightness.values) {
    final blocks = b == Brightness.dark ? HxBlocks.night : HxBlocks.day;
    final hx = paletteOf(HxDesign.sage, b);

    for (final (name, card, overrides, block) in _cards) {
      testWidgets('$name wears its tile, $b', (t) async {
        await pumpCard(t, card, overrides: overrides, brightness: b);
        final d = _surface(t, card.runtimeType);
        expect((d.color, d.gradient), (blocks.fill(block), null));
        expect(find.byType(HxDoodle), findsOneWidget);
        expect(
          dimTexts(
            t,
            find.byType(card.runtimeType),
            blocks.fill(block),
            skip: {'END FAST', 'START FASTING'}, // on a filled button
          ),
          isEmpty,
        );
      });

      testWidgets('$name keeps its standard wash, $b', (t) async {
        await pumpCard(
          t,
          card,
          overrides: overrides,
          brightness: b,
          design: HxDesign.standard,
        );
        expect(_surface(t, card.runtimeType).gradient, isNotNull);
        expect(find.byType(HxDoodle), findsNothing);
      });
    }

    testWidgets('recovery bars, $b', (t) async {
      for (final width in [halfCardWidth, 312.0]) {
        await pumpCard(
          t,
          const RecoverySummaryCard(),
          overrides: _recovery,
          brightness: b,
          width: width,
        );
        expect(_barColours(t), [hx.danger, hx.warning, hx.success]);
        await pumpCard(
          t,
          const RecoverySummaryCard(),
          overrides: _recovery,
          brightness: b,
          width: width,
          design: HxDesign.standard,
        );
        expect(_barColours(t), [Colors.red, Colors.amber, Colors.green]);
      }
    });

    testWidgets('the fasting button and ring, $b', (t) async {
      await pumpCard(
        t,
        const FastingTimerWidget(),
        overrides: _fast(active: true),
        brightness: b,
      );
      expect(
        t
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .valueColor!
            .value,
        hx.domainFasting,
      );
      expect(t.widget<Text>(find.text('END FAST')).style!.color, hx.onPrimary);
      expect(_surface(t, FastingTimerWidget).border, isNull);
    });

    testWidgets('an untaken supplement shows its empty circle, $b', (t) async {
      Color ring() => t
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.shape == BoxShape.circle)
          .border!
          .top
          .color;
      for (final design in HxDesign.values) {
        await pumpCard(
          t,
          const SupplementTrackerWidget(),
          overrides: _supplements(taken: false),
          brightness: b,
          design: design,
        );
        if (design == HxDesign.standard) {
          expect(ring(), paletteOf(design, b).outlineVariant);
        } else {
          final tile = blocks.fill(HxBlock.sand);
          expect(contrastOf(ring(), tile), greaterThanOrEqualTo(3));
        }
      }
    });

    testWidgets('supplement marks follow the palette, $b', (t) async {
      await pumpCard(
        t,
        const SupplementTrackerWidget(),
        overrides: _supplements(taken: true),
        brightness: b,
      );
      expect(t.widget<Text>(find.text('✓ Done')).style!.color, hx.success);
      expect(t.widget<Icon>(find.byIcon(Icons.check)).color, hx.onPrimary);
      await pumpCard(
        t,
        const SupplementTrackerWidget(),
        overrides: _supplements(taken: true),
        brightness: b,
        design: HxDesign.standard,
      );
      expect(t.widget<Text>(find.text('✓ Done')).style!.color, Colors.green);
      expect(t.widget<Icon>(find.byIcon(Icons.check)).color, Colors.white);
    });
  }

  for (final active in [true, false]) {
    testWidgets('fasting title fits at larger text, active $active', (t) async {
      for (final scale in [1.3, 1.5]) {
        await pumpCard(
          t,
          const FastingTimerWidget(),
          overrides: _fast(active: active),
          width: 312,
          textScale: scale,
        );
        expect(find.text('INTERMITTENT FASTING'), findsOneWidget);
        expect(t.takeException(), isNull, reason: 'at $scale');
      }
    });
  }

  testWidgets('the resizable ones fit a half slot and a stack', (t) async {
    for (final (card, overrides) in [
      (const RecoverySummaryCard(), _recovery),
      (const LabsEntryCard(), <Override>[]),
    ]) {
      for (final (width, height, scale) in [
        (halfCardWidth, null, 1.0),
        (halfCardWidth, null, 2.0),
        (halfCardWidth, 184.0, 1.0),
        (312.0, 184.0, 1.0),
      ]) {
        await pumpCard(
          t,
          card,
          overrides: overrides,
          width: width,
          height: height,
          textScale: scale,
        );
        expect(
          t.takeException(),
          isNull,
          reason: '${card.runtimeType} $width x $height @$scale',
        );
      }
    }
  });
}
