import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_widgets.dart';
import 'package:herculex/features/labs/application/labs_providers.dart';
import 'package:herculex/features/labs/domain/labs_models.dart';
import 'package:herculex/features/labs/presentation/labs_view.dart';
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

const _labsTitle = 'Herculex Labs';
const _pitch =
    'Discover what works for you. Your data, your personal laboratory.';
const _footer = 'Optional · Private · Science informed';
const _finding =
    'You lift noticeably more on the days that follow a night of at least '
    'seven and a half hours';

final _labsOn = [
  labsConsentProvider.overrideWithValue(
    const LabsConsent(enabled: true, categories: {LabsCategory.sleep}),
  ),
  labsSnapshotProvider.overrideWith(
    (ref, days) async => LabsSnapshot(
      period: LabsPeriod(DateTime(2026, 12), DateTime(2026, 12, 16)),
      generatedAt: DateTime(2026, 12, 16),
      findings: const [
        LabsFinding(
          id: 'a',
          category: LabsCategory.sleep,
          title: _finding,
          detail: '',
          support: '',
          points: [],
          coverage: 1,
          delta: 1,
        ),
      ],
    ),
  ),
];

/// The texts of [scope] that were cut off.
List<String> _cut(WidgetTester t, Finder scope) => [
  for (final p in t.renderObjectList<RenderParagraph>(
    find.descendant(of: scope, matching: find.byType(RichText)),
  ))
    if (p.didExceedMaxLines) p.text.toPlainText(),
];

/// Fails when [text] is drawn smaller than it was laid out, or breaks inside
/// a word.
void _expectReadable(WidgetTester t, String text) {
  final finder = find.text(text);
  expect(
    (t.getTopRight(finder) - t.getTopLeft(finder)).dx,
    closeTo(t.getSize(finder).width, 0.1),
    reason: '"$text" is shrunk',
  );
  final p = t.renderObject<RenderParagraph>(finder);
  expect(
    p.getMinIntrinsicWidth(double.infinity),
    lessThanOrEqualTo(p.size.width + 0.1),
    reason: '"$text" breaks inside a word',
  );
}

void main() {
  group('the Labs card', () {
    final card = find.byType(LabsEntryCard);

    for (final height in [null, 184.0]) {
      for (final scale in [1.0, 1.15]) {
        testWidgets('shows its whole text, half width, $height, $scale', (
          t,
        ) async {
          await pumpCard(
            t,
            const LabsEntryCard(),
            width: halfCardWidth,
            height: height,
            textScale: scale,
          );
          expect(find.text(_pitch), findsOneWidget);
          expect(find.text(_footer), findsNothing);
          _expectReadable(t, _labsTitle);
          _expectReadable(t, _pitch);
          expect(_cut(t, card), isEmpty);
          expect(t.takeException(), isNull);
        });
      }
    }

    testWidgets('lays out a long finding title, half width', (t) async {
      await pumpCard(
        t,
        const LabsEntryCard(),
        overrides: _labsOn,
        width: halfCardWidth,
      );
      expect(find.text(_finding), findsOneWidget);
      expect(_cut(t, card), isEmpty);
      expect(t.takeException(), isNull);
    });

    for (final width in [halfCardWidth, 312.0]) {
      for (final scale in [1.0, 1.15]) {
        testWidgets('keeps only its name in a low slot, $width, $scale', (
          t,
        ) async {
          await pumpCard(
            t,
            const LabsEntryCard(),
            width: width,
            height: 76,
            textScale: scale,
          );
          expect(find.text(_labsTitle), findsOneWidget);
          expect(find.text(_pitch), findsNothing);
          expect(find.text(_footer), findsNothing);
          _expectReadable(t, _labsTitle);
          expect(_cut(t, card), isEmpty);
          expect(t.takeException(), isNull);
        });
      }
    }

    testWidgets('keeps its footer at full width', (t) async {
      await pumpCard(t, const LabsEntryCard(), width: 312);
      expect(find.text(_footer), findsOneWidget);
    });

    testWidgets('is unchanged in Standard, half width', (t) async {
      await pumpCard(
        t,
        const LabsEntryCard(),
        design: HxDesign.standard,
        width: halfCardWidth,
      );
      expect(find.text(_pitch), findsOneWidget);
      expect(find.text(_footer), findsOneWidget);
    });
  });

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

    // A long exercise name, and one word with nowhere to break.
    const names = [
      'Incline Dumbbell Bench Press Paused Repetitions',
      'Abcdefghijabcdefghijabcdefghijabcdefghij',
    ];
    for (final (i, name) in names.indexed) {
      testWidgets('show a long name whole in Sage, name $i', (t) async {
        for (final width in [312.0, 260.0]) {
          for (final scale in [1.0, 1.3]) {
            for (final height in [null, 184.0]) {
              await pumpCard(
                t,
                const MiniWorkoutsCard(),
                overrides: _minis([_mini(1, name, 1)]),
                width: width,
                height: height,
                textScale: scale,
              );
              final at = '$width px at $scale, height $height';
              final p = t.renderObject<RenderParagraph>(find.text(name));
              expect(p.didExceedMaxLines, isFalse, reason: at);
              expect(p.overflow, isNot(TextOverflow.ellipsis), reason: at);
              final error = t.takeException();
              // The header row, not the name, overflows on the narrowest card
              // at large text (DEBT.md, "Sage leftovers").
              expect(
                error == null ||
                    (width == 260 &&
                        scale == 1.3 &&
                        '$error'.contains('pixels on the right')),
                isTrue,
                reason: '$at: $error',
              );
            }
          }
        }
      });
    }

    testWidgets('keep a name to one line in Standard', (t) async {
      await pumpCard(
        t,
        const MiniWorkoutsCard(),
        design: HxDesign.standard,
        overrides: _minis([_mini(1, _longName, 1)]),
        width: 312,
      );
      final name = t.widget<Text>(find.text(_longName));
      expect(name.maxLines, 1);
      expect(name.overflow, TextOverflow.ellipsis);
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
