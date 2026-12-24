import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/health/application/cycle_providers.dart';
import 'package:herculex/features/health/domain/cycle_adjuster.dart';
import 'package:herculex/features/health/presentation/cycle_tracking_view.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/domain/biomechanics_advisor.dart';
import 'package:herculex/features/programs/domain/program_csv.dart';
import 'package:herculex/features/programs/domain/program_personalizer.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/programs/domain/scheduled_workout_row.dart';
import 'package:herculex/features/programs/presentation/sheets/day_detail_sheet.dart';
import 'package:herculex/features/programs/presentation/widgets/program_personalization_card.dart';
import 'package:herculex/features/supplements/application/supplement_providers.dart';
import 'package:herculex/features/supplements/data/supplement_repository.dart';
import 'package:herculex/features/supplements/domain/supplement.dart';
import 'package:herculex/features/supplements/presentation/supplements_view.dart';
import 'package:herculex/features/workout_report/application/workout_report_providers.dart';

import '../support/card_harness.dart';
import '../support/test_database.dart';

/// The Supplements page on yesterday, with one of two doses taken and a
/// loading phase running. Returns yesterday.
Future<DateTime> _pumpSupplements(WidgetTester t, Brightness b) async {
  final now = DateTime.now();
  final yesterday = DateTime(now.year, now.month, now.day - 1);
  final supplements = [
    Supplement(
      id: 'creatine',
      name: 'Creatine',
      doseAmount: 5,
      doseUnit: 'g',
      loadingDoseAmount: 20,
      loadingDays: 14,
      loadingStartIso: yesterday.toIso8601String().substring(0, 10),
    ),
    const Supplement(id: 'omega3', name: 'Omega 3'),
  ];

  await pumpCard(
    t,
    const SupplementsView(),
    brightness: b,
    size: const Size(390, 3200),
    height: 3100,
    width: 390,
    prefs: {
      'supplements_config_v1': Supplement.listToJson(supplements),
      SupplementRepository.takenKeyForDate(yesterday): jsonEncode(['creatine']),
    },
    overrides: [
      supplementSelectedDateProvider.overrideWith((ref) => yesterday),
    ],
  );
  return yesterday;
}

/// Small coloured text on a wash of its own colour, in Sage.
void main() {
  for (final b in Brightness.values) {
    final hx = paletteOf(HxDesign.sage, b);

    /// Contrast of the text [label] against the box it sits on.
    double ratio(WidgetTester t, String label) {
      final text = find.text(label).first;
      Color? fill;
      t.element(text).visitAncestorElements((e) {
        if (e.widget case DecoratedBox(
          decoration: BoxDecoration(:final color?),
        )) {
          fill = color;
          return false;
        }
        return true;
      });
      final under = Color.alphaBlend(fill!, hx.surfaceContainer);
      return contrastOf(t.widget<Text>(text).style!.color!, under);
    }

    group('$b', () {
      for (final status in ScheduleStatus.all) {
        testWidgets('the $status chip of a planned day reads', (t) async {
          final db = (await t.runAsync(openTestDatabase))!;
          addTearDown(db.close);
          final date = DateTime(2026, 9, 14);
          final row = ScheduledWorkoutRow(
            schedule: ScheduledWorkoutData(
              id: 1,
              dateIso: '2026-09-14',
              orderIndex: 0,
              occurrenceIndex: 0,
              status: status,
              oneOffPlanJson: '{"name":"Easy run"}',
            ),
            day: null,
            week: null,
            program: null,
            exerciseCount: 4,
          );

          await pumpCard(
            t,
            DayDetailSheet(date: date, programId: null),
            brightness: b,
            size: const Size(390, 1200),
            height: 1100,
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              scheduleByDateProvider(
                ScheduleRange.week(date, programId: null),
              ).overrideWith(
                (ref) => Stream.value({
                  '2026-09-14': [row],
                }),
              ),
              scheduleCompletionProvider.overrideWith(
                (ref) => Stream.value(const {}),
              ),
            ],
          );

          expect(ratio(t, row.statusLabel), greaterThanOrEqualTo(4.5));
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 1));
        });
      }

      testWidgets('supplement chips and calendar numbers read', (t) async {
        final yesterday = await _pumpSupplements(t, b);
        // The header's fit is its own test below.
        t.takeException();

        // Two tracked days, one dose of two on the first: 25% on average.
        for (final label in ['Back to today', 'LOADING', 'Avg. 25%']) {
          expect(find.text(label), findsWidgets, reason: label);
          expect(ratio(t, label), greaterThanOrEqualTo(4.5), reason: label);
        }
        // Half of the doses taken: the day's cell in the calendar.
        final count = find.text('1/2');
        expect(count, findsWidgets);
        expect(ratio(t, '1/2'), greaterThanOrEqualTo(4.5), reason: '1/2');

        // The chosen weekday in the week strip.
        const days = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
        final day = days[yesterday.weekday - 1];
        expect(ratio(t, day), greaterThanOrEqualTo(4.5), reason: day);

        final chip = t
            .widgetList<ChoiceChip>(find.byType(ChoiceChip))
            .singleWhere((c) => c.selected);
        expect(
          contrastOf(
            chip.labelStyle!.color!,
            Color.alphaBlend(chip.selectedColor!, hx.surfaceContainer),
          ),
          greaterThanOrEqualTo(4.5),
          reason: 'selected range chip',
        );
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));
      });

      testWidgets('the date header fits on a past day', (t) async {
        await _pumpSupplements(t, b);

        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));
      });

      testWidgets('the cycle day chip reads in the purple phase', (t) async {
        await pumpCard(
          t,
          const CycleTrackingView(),
          brightness: b,
          size: const Size(390, 3200),
          height: 3100,
          width: 390,
          overrides: [
            cycleSettingsStreamProvider.overrideWith(
              (ref) => Stream.value(null),
            ),
            cycleAdjustmentProvider.overrideWith(
              (ref) async => const CycleAdjustmentResult(
                phase: CyclePhase.ovulatory,
                volumeFactor: 1,
                statusLabel: 'Normal volume',
                trainingRecommendation: 'Train as planned.',
                nutritionRecommendation: '',
                dayOfCycle: 13,
                totalCycleDays: 28,
                daysUntilNextPeriod: 14,
              ),
            ),
          ],
        );

        // A debug-only note about a ripple on this page, there before Sage.
        expect('${t.takeException()}', contains('ListTile'));
        expect(ratio(t, 'DAY 14'), greaterThanOrEqualTo(4.5));
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));
      });

      testWidgets('the liked swap badge reads', (t) async {
        await pumpCard(
          t,
          ProgramPersonalizationCard(
            options: const ProgramPersonalizationOptions(),
            result: const PersonalizedProgramResult(
              document: ProgramCsvDocument(
                name: 'P',
                weeks: 4,
                periodizationModel: 'linear',
                rows: [],
              ),
              swaps: [
                ProgramExerciseSwap(
                  originalName: 'Back Squat',
                  replacementName: 'Front Squat',
                  reason: PersonalizationReason.liked,
                  explanation: 'You like it.',
                  occurrences: 4,
                  enabled: true,
                ),
              ],
              biomechanics: BiomechanicsProfile(),
            ),
            onOptionsChanged: (_) {},
            initialExpanded: true,
          ),
          brightness: b,
          size: const Size(390, 1600),
          height: 1500,
        );

        expect(ratio(t, 'Liked'), greaterThanOrEqualTo(4.5));
      });
    });
  }
}
