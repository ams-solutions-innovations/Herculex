import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/presentation/widgets/insights_entry_card.dart';
import 'package:herculex/features/coach/application/coach_providers.dart';
import 'package:herculex/features/coach/domain/coach_day.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_line_card.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_look.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_check_in_card.dart';
import 'package:herculex/features/training_coaching/application/training_coaching_providers.dart';
import 'package:herculex/features/training_coaching/data/training_coaching_repository.dart';
import 'package:herculex/features/training_coaching/domain/training_coaching.dart';
import 'package:herculex/features/training_coaching/presentation/widgets/training_coaching_panel.dart';
import 'package:herculex/features/weekly_report/application/weekly_report_providers.dart';
import 'package:herculex/features/weekly_report/domain/iso_week.dart';
import 'package:herculex/features/weekly_report/presentation/widgets/weekly_report_ready_card.dart';
import 'package:herculex/features/workout_import/application/health_import_providers.dart';
import 'package:herculex/features/workout_import/domain/health_workout.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_import/presentation/missed_workout_card.dart';

import '../../support/card_harness.dart';

const _night = '2026-12-19';

final _weekly = [
  weeklyReportReadyProvider.overrideWithValue(const IsoWeek(2026, 51)),
];

final _missed = [
  healthImportSourceProvider.overrideWith((ref) => ImportSource.appleHealth),
  missedHealthWorkoutsProvider.overrideWith(
    (ref) async => [
      HealthWorkout(
        id: 'run',
        activity: 'Running',
        start: DateTime(2026, 12, 18, 7),
        end: DateTime(2026, 12, 18, 8),
        appId: 'x',
        appName: 'Watch',
      ),
    ],
  ),
];

final _signal = CoachingSignal(
  kind: CoachingKind.reduceSets,
  key: 'rdl',
  title: 'Review Romanian deadlift volume',
  detail: 'You completed 2 of 4 planned sets.',
  evidence: const ['1'],
  source: CoachingObservation({'at': '2026-12-01T10:00:00', 'session': 's'}),
);

class _FakeCoaching extends Fake implements TrainingCoachingRepository {
  @override
  CoachingSignal signal(TrainingCoachingProposalData row) => _signal;
}

final _coaching = [
  trainingCoachingRepositoryProvider.overrideWithValue(_FakeCoaching()),
  trainingCoachingProvider(null).overrideWith(
    (ref) => Stream.value([
      TrainingCoachingProposalData(
        id: 7,
        programId: 1,
        sourceSessionId: 1,
        kind: 'reduceSets',
        status: 'proposed',
        proposalKey: 'key',
        payloadJson: jsonEncode({'signal': _signal.toJson()}),
        createdAt: DateTime(2026, 12, 1),
      ),
    ]),
  ),
];

CoachItem _item(CoachDomain domain) => CoachItem(
  id: domain.name,
  domain: domain,
  kind: CoachKind.tip,
  priority: 80,
  certainty: CoachCertainty.measured,
  headline: 'Go to bed early',
  body: 'You slept 6h.',
  cooldownKey: domain.name,
  action: const CoachOpenRoute('Open', '/x'),
);

List<Override> _coach(CoachDomain domain) => [
  coachDayProvider.overrideWith(
    (ref) async => CoachDay(subject: _item(domain)),
  ),
  coachShownRecorderProvider.overrideWithValue((_) async {}),
];

List<Override> _checkIn({required bool answered}) => [
  sleepCheckInForDayProvider(_night).overrideWith(
    (ref) => Stream.value((
      checkIn: answered
          ? SleepCheckIn(
              dateIso: _night,
              mood: SleepMood.great,
              savedAt: DateTime(2026, 12, 19, 8),
            )
          : null,
      skipped: false,
    )),
  ),
];

/// (name, card, overrides, tile)
final _cards = <(String, Widget, List<Override>, HxBlock)>[
  ('weekly report', const WeeklyReportReadyCard(), _weekly, HxBlock.sand),
  ('missed workout', const MissedWorkoutCard(), _missed, HxBlock.training),
  for (final domain in CoachDomain.values)
    (
      'coach line, ${domain.name}',
      const CoachLineCard(),
      _coach(domain),
      switch (domain) {
        CoachDomain.sleep => HxBlock.sleep,
        CoachDomain.food => HxBlock.food,
        CoachDomain.training => HxBlock.training,
        CoachDomain.body => HxBlock.body,
        CoachDomain.labs => HxBlock.sand,
      },
    ),
  ('insights entry', const InsightsEntryCard(), const [], HxBlock.sand),
  (
    'check-in question',
    const SleepCheckInCard(night: _night),
    _checkIn(answered: false),
    HxBlock.sand,
  ),
  (
    'check-in answer',
    const SleepCheckInCard(night: _night, showAnswer: true),
    _checkIn(answered: true),
    HxBlock.sand,
  ),
];

/// The card's own surface, whichever widget draws it.
Finder _surface(Widget card) => switch (card) {
  SleepCheckInCard() => find.byType(GlassContainer),
  _ => find.byType(HxCard),
};

void main() {
  for (final b in Brightness.values) {
    final blocks = b == Brightness.dark ? HxBlocks.night : HxBlocks.day;

    for (final (name, card, overrides, block) in _cards) {
      testWidgets('$name wears its tile, $b', (t) async {
        await pumpCard(t, card, overrides: overrides, brightness: b);
        final surface = _surface(card);
        expect(wears(t, surface, blocks.fill(block)), isTrue);
        expect(dimTexts(t, surface, blocks.fill(block)), isEmpty);
      });

      testWidgets('$name keeps its standard look, $b', (t) async {
        await pumpCard(
          t,
          card,
          overrides: overrides,
          design: HxDesign.standard,
          brightness: b,
        );
        final box = t.widget<DecoratedBox>(
          find
              .descendant(
                of: _surface(card),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        final d = box.decoration as BoxDecoration;
        if (card is SleepCheckInCard) {
          final hx = paletteOf(HxDesign.standard, b);
          expect(
            d.color,
            hx.glassFill.withValues(alpha: hx.isDark ? 0.72 : 0.78),
          );
        } else {
          expect(d.gradient, isNotNull);
        }
      });
    }

    testWidgets('training coaching wears the training tile, $b', (t) async {
      await pumpCard(
        t,
        const TrainingCoachingPanel(),
        overrides: _coaching,
        brightness: b,
      );
      expect(t.widget<Card>(find.byType(Card)).color, blocks.training);
      expect(dimTexts(t, find.byType(Card), blocks.training), isEmpty);
      // The tonal button must not melt into the tile.
      final button = t.widget<Material>(
        find
            .descendant(
              of: find.byType(FilledButton),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(button.color, isNot(blocks.training));

      await pumpCard(
        t,
        const TrainingCoachingPanel(),
        overrides: _coaching,
        design: HxDesign.standard,
        brightness: b,
      );
      expect(t.widget<Card>(find.byType(Card)).color, isNull);
    });

    testWidgets('the coach button is not the tile colour, $b', (t) async {
      final hx = paletteOf(HxDesign.sage, b);
      for (final domain in CoachDomain.values) {
        await pumpCard(
          t,
          const CoachLineCard(),
          overrides: _coach(domain),
          brightness: b,
        );
        final button = t.widget<Material>(
          find
              .descendant(
                of: find.byType(FilledButton),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(button.color, hx.surfaceContainer, reason: domain.name);
        expect(
          DefaultTextStyle.of(t.element(find.text('Open'))).style.color,
          hx.onSurface,
        );
      }
    });
  }

  test('each coach subject has its area', () {
    expect(CoachDomain.values.map(coachBlock), [
      for (final d in CoachDomain.values)
        switch (d) {
          CoachDomain.sleep => HxBlock.sleep,
          CoachDomain.food => HxBlock.food,
          CoachDomain.training => HxBlock.training,
          CoachDomain.body => HxBlock.body,
          CoachDomain.labs => HxBlock.sand,
        },
    ]);
  });
}
