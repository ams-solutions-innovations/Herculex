import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/in_app_notification_overlay.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/nutrition/application/tdee_providers.dart';
import 'package:herculex/features/nutrition/domain/diet_phase.dart';
import 'package:herculex/features/nutrition/domain/phase_eligibility.dart';
import 'package:herculex/features/nutrition/domain/tdee_trend.dart';
import 'package:herculex/features/physique/application/physique_providers.dart';
import 'package:herculex/features/physique/application/physique_roadmap_suggestion_provider.dart';
import 'package:herculex/features/physique/data/physique_roadmap_repository.dart';
import 'package:herculex/features/physique/domain/physique_guardrails.dart';
import 'package:herculex/features/physique/domain/physique_roadmap.dart';
import 'package:herculex/features/physique/presentation/sheets/roadmap_editor_sheet.dart';
import 'package:herculex/features/profile/domain/profile.dart';

import '../../../support/fake_clock.dart';

const _goalId = 1;

class _FakeRoadmapRepository implements PhysiqueRoadmapRepository {
  List<RoadmapPhaseDraft>? saved;
  bool? accepted;
  double? savedStartKg;
  DateTime? savedStartedAt;
  int calls = 0;

  @override
  Future<void> replaceRoadmap(
    int goalId,
    List<RoadmapPhaseDraft> drafts, {
    bool accept = false,
    double? startWeightKg,
    DateTime? startedAt,
  }) async {
    calls++;
    savedStartedAt = startedAt;
    savedStartKg = startWeightKg;
    saved = drafts;
    accepted = accept;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

PhysiqueGoalData _goal({
  bool accepted = false,
  double? startWeightKg = 90,
  double? targetBf = 12,
}) => PhysiqueGoalData(
  id: _goalId,
  status: 'active',
  source: 'ai_analysis',
  targetAestheticStyle: 'Lean athletic',
  timeframeRange: '6 months',
  estimatedMonths: 6,
  targetBfPercent: targetBf,
  startWeightKg: startWeightKg,
  startedAt: DateTime(2026, 9, 1),
  roadmapAcceptedAt: accepted ? DateTime(2026, 9, 2) : null,
);

PhysiqueRoadmapPhaseData _row(
  int id,
  DietPhase phase,
  int weeks, {
  String status = 'upcoming',
  double? rate,
  bool capped = false,
}) => PhysiqueRoadmapPhaseData(
  id: id,
  goalId: _goalId,
  orderIndex: id,
  phaseType: phase.name,
  plannedWeeks: weeks,
  targetWeightKg: 80.0 + id,
  targetBfPercent: null,
  weeklyRateKg: rate,
  tempoCapped: capped,
  status: status,
);

final _threePhases = [
  _row(1, DietPhase.cut, 12, rate: 0.5, capped: true),
  _row(2, DietPhase.maintain, 4, rate: 0),
  _row(3, DietPhase.recomp, 8, rate: 0),
];

PhysiqueRoadmapProposal _suggestion() => const PhysiqueRoadmapProposal(
  phases: [
    RoadmapPhaseDraft(
      phase: DietPhase.bulk,
      plannedWeeks: 20,
      weeklyRateKg: 0.3,
    ),
  ],
  eligibility: PhaseEligibility.unrestricted(),
  requestedDirection: DietPhase.bulk,
  wasCoerced: false,
);

Widget _host({
  required ThemeData theme,
  required _FakeRoadmapRepository repo,
  List<PhysiqueRoadmapPhaseData>? phases,
  PhysiqueGoalData? goal,
  PhaseEligibility eligibility = const PhaseEligibility.unrestricted(),
  PhysiqueRoadmapProposal? suggestion,
  Profile? profile,
  DateTime? now,
  List<WeightLog> logs = const [],
}) {
  return ProviderScope(
    overrides: [
      physiqueRoadmapRepositoryProvider.overrideWithValue(repo),
      physiqueGoalProvider(
        _goalId,
      ).overrideWith((ref) => Stream.value(goal ?? _goal())),
      physiqueRoadmapPhasesProvider(
        _goalId,
      ).overrideWith((ref) => Stream.value(phases ?? _threePhases)),
      physiqueRoadmapEligibilityProvider(
        _goalId,
      ).overrideWith((ref) => eligibility),
      physiqueRoadmapSuggestionProvider(
        _goalId,
      ).overrideWith((ref) => suggestion),
      profileProvider.overrideWith((ref) => Stream.value(profile)),
      physiqueWeightLogsProvider.overrideWith((ref) => Stream.value(logs)),
      maintenanceKcalProvider.overrideWith((ref) => 2500),
      if (now != null) clockProvider.overrideWithValue(FakeClock(now)),
      weightFormatProvider.overrideWithValue(
        const WeightFormat(MeasurementUnit.metric),
      ),
    ],
    child: MaterialApp(
      builder: (context, child) => InAppNotificationHost(child: child!),
      theme: theme,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () =>
                  RoadmapEditorSheet.show(context, goalId: _goalId),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _open(WidgetTester tester, Widget host) async {
  tester.view.physicalSize = const Size(400, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(host);
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Profile _profile(double? kg, {double? targetKg}) => Profile(
  goal: FitnessGoal.weightLoss,
  activityLevel: ActivityLevel.active,
  ageYears: 30,
  weightKg: kg,
  targetWeightKg: targetKg,
);

double _y(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text).first).dy;

void _performCustom(WidgetTester tester, String label, int nth) {
  final owner = tester.binding.renderViews.first.owner!.semanticsOwner!;
  final id = CustomSemanticsAction.getIdentifier(
    CustomSemanticsAction(label: label),
  );
  final nodes = <SemanticsNode>[];
  void walk(SemanticsNode n) {
    if (n.getSemanticsData().customSemanticsActionIds?.contains(id) ?? false) {
      nodes.add(n);
    }
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(owner.rootSemanticsNode!);
  owner.performAction(
    (nth < 0 ? nodes.last : nodes[nth]).id,
    SemanticsAction.customAction,
    id,
  );
}

bool _hasCustom(WidgetTester tester, String label) {
  final owner = tester.binding.renderViews.first.owner!.semanticsOwner!;
  final id = CustomSemanticsAction.getIdentifier(
    CustomSemanticsAction(label: label),
  );
  var found = false;
  void walk(SemanticsNode n) {
    if (n.getSemanticsData().customSemanticsActionIds?.contains(id) ?? false) {
      found = true;
    }
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(owner.rootSemanticsNode!);
  return found;
}

void main() {
  for (final t in [
    ('light', AppTheme.lightTheme),
    ('dark', AppTheme.darkTheme),
  ]) {
    final theme = t.$2;
    final name = t.$1;

    group('RoadmapEditorSheet ($name)', () {
      testWidgets('shows persisted non-done phases with tempo labels', (
        tester,
      ) async {
        await _open(
          tester,
          _host(
            theme: theme,
            repo: _FakeRoadmapRepository(),
            phases: [
              _row(0, DietPhase.bulk, 6, status: 'done'),
              ..._threePhases,
            ],
          ),
        );
        expect(find.text('Your roadmap'), findsOneWidget);
        expect(
          find.text(
            'You decide where you start, where you end and how fast. Nothing '
            'changes your calories until you set targets.',
          ),
          findsOneWidget,
        );
        expect(find.text('Accept roadmap'), findsOneWidget);
        expect(find.text('Bulk'), findsNothing);
        expect(find.text('Cut'), findsOneWidget);
        expect(find.text('12 weeks'), findsOneWidget);
        expect(find.text('About 0.5 kg per week'), findsOneWidget);
        expect(find.text('Paced to a safe weekly rate'), findsOneWidget);
        expect(find.text('Hold your weight steady'), findsOneWidget);
        expect(
          find.text('Weight stays flat while body composition shifts'),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.drag_indicator_rounded), findsNWidgets(3));
        expect(find.byIcon(Icons.delete_outline_rounded), findsNWidgets(3));
      });

      testWidgets('accepted goal reads Save roadmap', (tester) async {
        await _open(
          tester,
          _host(
            theme: theme,
            repo: _FakeRoadmapRepository(),
            goal: _goal(accepted: true),
          ),
        );
        expect(find.text('Save roadmap'), findsOneWidget);
        expect(find.text('Accept roadmap'), findsNothing);
      });

      testWidgets('stepper changes weeks and clamps at 2 and 52', (
        tester,
      ) async {
        await _open(
          tester,
          _host(
            theme: theme,
            repo: _FakeRoadmapRepository(),
            phases: [
              _row(1, DietPhase.cut, 3),
              _row(2, DietPhase.maintain, 52),
            ],
          ),
        );
        await tester.tap(
          find.widgetWithIcon(IconButton, Icons.remove_rounded).first,
        );
        await tester.pump();
        expect(find.text('2 weeks'), findsOneWidget);
        final fewer = tester.widget<IconButton>(
          find.widgetWithIcon(IconButton, Icons.remove_rounded).first,
        );
        expect(fewer.onPressed, isNull);
        final more = tester.widget<IconButton>(
          find.widgetWithIcon(IconButton, Icons.add_rounded).last,
        );
        expect(more.onPressed, isNull);
        await tester.tap(
          find.widgetWithIcon(IconButton, Icons.add_rounded).first,
        );
        await tester.pump();
        expect(find.text('3 weeks'), findsOneWidget);
      });

      testWidgets('delete shows Undo that restores the row at its index', (
        tester,
      ) async {
        await _open(
          tester,
          _host(theme: theme, repo: _FakeRoadmapRepository()),
        );
        await tester.tap(find.byIcon(Icons.delete_outline_rounded).at(1));
        await tester.pump();
        expect(find.text('Maintenance'), findsNothing);
        // The notice pill's text appears once its entrance has settled.
        await tester.pump(const Duration(milliseconds: 1200));
        expect(find.text('Phase removed'), findsOneWidget);
        await tester.tap(find.text('Undo'));
        await tester.pump();
        expect(find.text('Maintenance'), findsOneWidget);
        expect(_y(tester, 'Cut') < _y(tester, 'Maintenance'), isTrue);
        expect(_y(tester, 'Maintenance') < _y(tester, 'Recomp'), isTrue);
      });

      testWidgets('the last remaining phase cannot be deleted', (tester) async {
        await _open(
          tester,
          _host(
            theme: theme,
            repo: _FakeRoadmapRepository(),
            phases: [_row(1, DietPhase.maintain, 4)],
          ),
        );
        final del = tester.widget<IconButton>(
          find.widgetWithIcon(IconButton, Icons.delete_outline_rounded),
        );
        expect(del.onPressed, isNull);
      });

      testWidgets('Move up / Move down semantics reorder without dragging', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _open(
          tester,
          _host(theme: theme, repo: _FakeRoadmapRepository()),
        );
        expect(_hasCustom(tester, 'Move up'), isTrue);
        expect(_hasCustom(tester, 'Move down'), isTrue);
        // First row (Cut) moves down: Maintain now precedes Cut.
        _performCustom(tester, 'Move down', 0);
        await tester.pumpAndSettle();
        expect(_y(tester, 'Maintenance') < _y(tester, 'Cut'), isTrue);
        expect(_y(tester, 'Cut') < _y(tester, 'Recomp'), isTrue);
        // Move the last row up.
        _performCustom(tester, 'Move up', -1);
        await tester.pumpAndSettle();
        expect(_y(tester, 'Recomp') < _y(tester, 'Cut'), isTrue);
        handle.dispose();
      });

      testWidgets('single row exposes no move actions', (tester) async {
        final handle = tester.ensureSemantics();
        await _open(
          tester,
          _host(
            theme: theme,
            repo: _FakeRoadmapRepository(),
            phases: [_row(1, DietPhase.maintain, 4)],
          ),
        );
        expect(_hasCustom(tester, 'Move up'), isFalse);
        expect(_hasCustom(tester, 'Move down'), isFalse);
        handle.dispose();
      });

      testWidgets('drag handle reorder smoke test', (tester) async {
        await _open(
          tester,
          _host(theme: theme, repo: _FakeRoadmapRepository()),
        );
        final handle = find.byIcon(Icons.drag_indicator_rounded).first;
        final gesture = await tester.startGesture(tester.getCenter(handle));
        await tester.pump(const Duration(milliseconds: 100));
        for (var i = 0; i < 5; i++) {
          await gesture.moveBy(const Offset(0, 60));
          await tester.pump(const Duration(milliseconds: 50));
        }
        await gesture.up();
        await tester.pumpAndSettle();
        expect(_y(tester, 'Cut') > _y(tester, 'Maintenance'), isTrue);
      });

      testWidgets('restricted phases are disabled with the reason shown', (
        tester,
      ) async {
        await _open(
          tester,
          _host(
            theme: theme,
            repo: _FakeRoadmapRepository(),
            eligibility: PhysiqueGuardrails.ageEligibility(16),
          ),
        );
        expect(
          find.textContaining('Cut and Bulk are not available under 18'),
          findsOneWidget,
        );
        await tester.tap(find.text('Add phase'));
        await tester.pump();
        // The row list still shows Cut; the picker adds a second "Cut" pill.
        expect(find.text('Cut'), findsNWidgets(2));
        final rows = find.text('Bulk');
        expect(rows, findsOneWidget);
        await tester.tap(rows);
        await tester.pump();
        // Bulk was ignored: still three rows.
        expect(find.byIcon(Icons.delete_outline_rounded), findsNWidgets(3));
        // Allowed phase appends with 8 weeks.
        await tester.tap(find.text('Lean bulk'));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.delete_outline_rounded), findsNWidgets(4));
        expect(find.text('8 weeks'), findsNWidgets(2));
      });

      testWidgets('reset to suggestion confirms, then replaces drafts', (
        tester,
      ) async {
        await _open(
          tester,
          _host(
            theme: theme,
            repo: _FakeRoadmapRepository(),
            suggestion: _suggestion(),
          ),
        );
        await tester.tap(find.text('Reset to suggestion'));
        await tester.pumpAndSettle();
        expect(find.text('Reset your roadmap?'), findsOneWidget);
        await tester.tap(find.text('Keep my edits'));
        await tester.pumpAndSettle();
        expect(find.text('Cut'), findsOneWidget);
        await tester.tap(find.text('Reset to suggestion'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reset roadmap'));
        await tester.pumpAndSettle();
        expect(find.text('Cut'), findsNothing);
        expect(find.text('Bulk'), findsOneWidget);
        expect(find.text('20 weeks'), findsOneWidget);
      });

      testWidgets('reset is hidden without a suggestion', (tester) async {
        await _open(
          tester,
          _host(theme: theme, repo: _FakeRoadmapRepository()),
        );
        expect(find.text('Reset to suggestion'), findsNothing);
      });

      testWidgets('accept retargets with a weight and passes accept: true', (
        tester,
      ) async {
        final repo = _FakeRoadmapRepository();
        await _open(
          tester,
          _host(theme: theme, repo: repo, profile: _profile(90)),
        );
        await tester.tap(find.text('Accept roadmap'));
        await tester.pumpAndSettle();
        expect(repo.calls, 1);
        expect(repo.accepted, isTrue);
        // retarget recomputes targets; the fixtures' 81.0 is replaced.
        expect(repo.saved!.length, 3);
        expect(repo.saved!.first.targetWeightKg, isNot(81.0));
        expect(find.text('Your roadmap'), findsNothing);
      });

      testWidgets('saving an accepted roadmap passes accept: false', (
        tester,
      ) async {
        final repo = _FakeRoadmapRepository();
        await _open(
          tester,
          _host(theme: theme, repo: repo, goal: _goal(accepted: true)),
        );
        await tester.tap(find.text('Save roadmap'));
        await tester.pumpAndSettle();
        expect(repo.accepted, isFalse);
      });

      testWidgets(
        'no start weight: drafts saved as-is and Add phase is disabled',
        (tester) async {
          final repo = _FakeRoadmapRepository();
          await _open(
            tester,
            _host(
              theme: theme,
              repo: repo,
              goal: _goal(startWeightKg: null, targetBf: null),
            ),
          );
          expect(
            find.text('Add your weight in Profile to add phases.'),
            findsOneWidget,
          );
          final add = tester.widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Add phase'),
          );
          expect(add.onPressed, isNull);
          // Reorder, resize and remove still work.
          await tester.tap(
            find.widgetWithIcon(IconButton, Icons.add_rounded).first,
          );
          await tester.pump();
          await tester.tap(find.text('Accept roadmap'));
          await tester.pumpAndSettle();
          final saved = repo.saved!;
          expect(saved.first.plannedWeeks, 13);
          expect(saved.first.targetWeightKg, 81.0);
          expect(saved.first.weeklyRateKg, 0.5);
          expect(saved.first.tempoCapped, isTrue);
          expect(saved[1].targetWeightKg, 82.0);
        },
      );

      // The founder's roadmap: at 92.8 kg with 85 kg in the profile, an added
      // cut ended at 90.5 kg, eight weeks of pace, and nothing could change
      // it. At 2500 kcal the default pace is 0.5 kg a week.
      testWidgets('an added cut ends at the profile\'s target weight', (
        tester,
      ) async {
        final repo = _FakeRoadmapRepository();
        await _open(
          tester,
          _host(
            theme: theme,
            repo: repo,
            phases: [_row(1, DietPhase.maintain, 4, rate: 0)],
            profile: _profile(92.8, targetKg: 85),
          ),
        );
        await tester.tap(find.text('Add phase'));
        await tester.pump();
        await tester.tap(find.text('Cut'));
        await tester.pumpAndSettle();

        expect(find.text('Ends at 85 kg'), findsOneWidget);
        await tester.tap(find.text('Accept roadmap'));
        await tester.pumpAndSettle();
        expect(repo.saved!.last.phase, DietPhase.cut);
        expect(repo.saved!.last.targetWeightKg, 85);
      });

      testWidgets('the end weight can be typed', (tester) async {
        final repo = _FakeRoadmapRepository();
        await _open(
          tester,
          _host(
            theme: theme,
            repo: repo,
            phases: [
              _row(1, DietPhase.cut, 8, rate: 0.2838),
              _row(2, DietPhase.maintain, 4, rate: 0),
            ],
            profile: _profile(92.8),
          ),
        );
        await tester.tap(find.text('Ends at 90.5 kg'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '85');
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(find.text('Ends at 85 kg'), findsOneWidget);
        await tester.tap(find.text('Accept roadmap'));
        await tester.pumpAndSettle();
        expect(repo.saved!.map((d) => d.targetWeightKg), [85, 85]);
      });

      testWidgets('a cut cannot end higher than it starts', (tester) async {
        await _open(
          tester,
          _host(
            theme: theme,
            repo: _FakeRoadmapRepository(),
            phases: [_row(1, DietPhase.cut, 8, rate: 0.2838)],
            profile: _profile(92.8),
          ),
        );
        await tester.tap(find.text('Ends at 90.5 kg'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '95');
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(find.textContaining('has to end lower'), findsOneWidget);
        expect(find.text('Ends at 90.5 kg'), findsOneWidget);
      });

      testWidgets('one tap ends the roadmap at the target weight', (
        tester,
      ) async {
        await _open(
          tester,
          _host(
            theme: theme,
            repo: _FakeRoadmapRepository(),
            phases: [_row(1, DietPhase.cut, 8, rate: 0.2838)],
            profile: _profile(92.8, targetKg: 85),
          ),
        );
        await tester.tap(find.text('End at your target weight, 85 kg'));
        await tester.pumpAndSettle();

        expect(find.text('Ends at 85 kg'), findsOneWidget);
        expect(find.textContaining('End at your target'), findsNothing);
      });

      group('start, goal and pace', () {
        String summary(WidgetTester tester) =>
            tester.widget<Text>(find.byKey(const Key('plan-summary'))).data!;

        Finder inTile(String key, String text) => find.descendant(
          of: find.byKey(Key(key)),
          matching: find.text(text),
        );

        Future<void> pickStart(WidgetTester tester, String option) async {
          await tester.tap(find.byKey(const Key('plan-start')));
          await tester.pumpAndSettle();
          await tester.tap(find.text(option));
          await tester.pumpAndSettle();
        }

        Future<void> type(WidgetTester tester, String tile, String kg) async {
          if (tile == 'plan-start') {
            await pickStart(tester, 'Custom');
          } else {
            await tester.tap(find.byKey(Key(tile)));
            await tester.pumpAndSettle();
          }
          await tester.enterText(find.byType(TextField), kg);
          await tester.pump();
          await tester.tap(find.text('Save'));
          await tester.pumpAndSettle();
        }

        Future<_FakeRoadmapRepository> open(
          WidgetTester tester, {
          PhysiqueGoalData? goal,
          List<PhysiqueRoadmapPhaseData>? phases,
          List<WeightLog>? logs,
        }) async {
          final repo = _FakeRoadmapRepository();
          await _open(
            tester,
            _host(
              theme: theme,
              repo: repo,
              goal: goal ?? _goal(accepted: true, startWeightKg: null),
              phases:
                  phases ??
                  [
                    _row(1, DietPhase.cut, 8, rate: 0.2838),
                    _row(2, DietPhase.maintain, 4, rate: 0),
                  ],
              profile: _profile(92.8),
              now: DateTime(2026, 12, 26, 22),
              logs:
                  logs ??
                  [
                    WeightLog(DateTime(2026, 12, 4), 95),
                    WeightLog(DateTime(2026, 12, 24), 90.8),
                    WeightLog(DateTime(2026, 12, 26), 92.8),
                  ],
            ),
          );
          return repo;
        }

        testWidgets('starts from the weight in the app', (tester) async {
          await open(tester);
          expect(inTile('plan-start', '92.8 kg'), findsOneWidget);
          expect(inTile('plan-goal', '90.5 kg'), findsOneWidget);
        });

        testWidgets('a goal and a pace say how long it takes', (tester) async {
          final repo = await open(tester);
          await type(tester, 'plan-goal', '85');
          await tester.tap(find.text('Normal'));
          await tester.pumpAndSettle();
          expect(
            summary(tester),
            '0.49 kg a week · 16 weeks · until Apr 17, 2027',
          );
          expect(find.textContaining('lose some muscle'), findsNothing);

          await tester.tap(find.text('Fast'));
          await tester.pumpAndSettle();
          expect(summary(tester), contains('11 weeks'));
          expect(find.textContaining('lose some muscle'), findsOneWidget);
          expect(inTile('plan-goal', '85 kg'), findsOneWidget);

          await tester.tap(find.text('Save roadmap'));
          await tester.pumpAndSettle();
          expect(repo.saved!.map((d) => d.targetWeightKg), [85, 85]);
          expect(repo.saved!.first.plannedWeeks, 11);
          expect(repo.savedStartKg, 92.8);
        });

        testWidgets('a typed start weight is saved with the plan', (
          tester,
        ) async {
          final repo = await open(tester);
          await type(tester, 'plan-start', '95');
          expect(inTile('plan-start', '95 kg'), findsOneWidget);
          expect(inTile('plan-goal', '90.5 kg'), findsOneWidget);
          await tester.tap(find.text('Save roadmap'));
          await tester.pumpAndSettle();
          expect(repo.savedStartKg, 95);
          expect(repo.saved!.first.targetWeightKg, 90.5);
        });

        testWidgets('a start typed earlier can go back to the app weight', (
          tester,
        ) async {
          final repo = await open(
            tester,
            goal: _goal(accepted: true, startWeightKg: 95),
          );
          expect(inTile('plan-start', '95 kg'), findsOneWidget);
          await pickStart(tester, 'Latest: 92.8 kg');
          expect(inTile('plan-start', '92.8 kg'), findsOneWidget);
          await tester.tap(find.text('Save roadmap'));
          await tester.pumpAndSettle();
          expect(repo.savedStartKg, 92.8);
          expect(repo.savedStartedAt, DateTime(2026, 12, 26));
        });

        testWidgets('the first weigh-in brings its day, not more weeks', (
          tester,
        ) async {
          final repo = await open(tester);
          await type(tester, 'plan-goal', '85');
          await tester.tap(find.text('Normal'));
          await tester.pumpAndSettle();
          expect(summary(tester), contains('16 weeks'));

          await pickStart(tester, 'Day 1: 95 kg');
          expect(inTile('plan-start', '95 kg'), findsOneWidget);
          expect(inTile('plan-goal', '85 kg'), findsOneWidget);
          // Three weeks have passed since Dec 4; sixteen are still ahead.
          expect(
            summary(tester),
            '0.49 kg a week · 16 weeks left · until Apr 16, 2027',
          );

          // A faster pace keeps the start.
          await tester.tap(find.text('Fast'));
          await tester.pumpAndSettle();
          expect(summary(tester), contains('11 weeks left'));
          await tester.tap(find.text('Normal'));
          await tester.pumpAndSettle();

          await tester.tap(find.text('Save roadmap'));
          await tester.pumpAndSettle();
          expect(repo.savedStartKg, 95);
          expect(repo.savedStartedAt, DateTime(2026, 12, 4));
          expect(repo.saved!.first.plannedWeeks, 19);
          expect(repo.saved!.first.targetWeightKg, 85);
        });

        testWidgets('a hold turned into a cut keeps the picked day', (
          tester,
        ) async {
          final repo = await open(
            tester,
            phases: [_row(1, DietPhase.maintain, 4, rate: 0)],
          );
          await pickStart(tester, 'Day 1: 95 kg');
          await type(tester, 'plan-goal', '85');
          expect(find.text('Ends at 85 kg'), findsOneWidget);
          await tester.tap(find.text('Save roadmap'));
          await tester.pumpAndSettle();
          expect(repo.saved!.first.phase, DietPhase.cut);
          expect(repo.saved!.first.plannedWeeks, 19);
          expect(repo.saved!.first.targetWeightKg, 85);
        });

        testWidgets('a weigh-in from too long ago says so', (tester) async {
          await open(tester, logs: [WeightLog(DateTime(2026), 95)]);
          await type(tester, 'plan-goal', '85');
          await pickStart(tester, 'Day 1: 95 kg');
          expect(find.textContaining('more than a year'), findsOneWidget);
          expect(inTile('plan-start', '92.8 kg'), findsOneWidget);
        });

        testWidgets('a typed start has no day of its own', (tester) async {
          final repo = await open(tester);
          await pickStart(tester, 'Day 1: 95 kg');
          await type(tester, 'plan-start', '94');
          expect(inTile('plan-start', '94 kg'), findsOneWidget);
          await tester.tap(find.text('Save roadmap'));
          await tester.pumpAndSettle();
          expect(repo.savedStartKg, 94);
          expect(repo.savedStartedAt, isNull);
        });

        testWidgets('only a weigh-in from before today is offered', (
          tester,
        ) async {
          await open(tester, logs: [WeightLog(DateTime(2026, 12, 26), 92.8)]);
          await tester.tap(find.byKey(const Key('plan-start')));
          await tester.pumpAndSettle();
          expect(find.textContaining('Day 1'), findsNothing);
          expect(find.text('Latest: 92.8 kg'), findsOneWidget);
        });

        testWidgets('a finished phase keeps the first day', (tester) async {
          await open(
            tester,
            phases: [
              _row(1, DietPhase.cut, 8, status: 'done', rate: 0.28),
              _row(2, DietPhase.cut, 8, status: 'current', rate: 0.28),
            ],
          );
          await tester.tap(find.byKey(const Key('plan-start')));
          await tester.pumpAndSettle();
          expect(find.textContaining('Day 1'), findsNothing);
        });

        testWidgets('a stored start weight is left alone', (tester) async {
          final repo = await open(
            tester,
            goal: _goal(accepted: true, startWeightKg: 95),
          );
          await tester.tap(find.text('Save roadmap'));
          await tester.pumpAndSettle();
          expect(repo.savedStartKg, isNull);
        });

        testWidgets('a hold gets its goal, and only then a pace', (
          tester,
        ) async {
          await open(tester, phases: [_row(1, DietPhase.maintain, 4, rate: 0)]);
          expect(inTile('plan-goal', 'Set a weight'), findsOneWidget);
          expect(find.text('Fast'), findsNothing);
          await type(tester, 'plan-goal', '85');
          expect(find.text('Fast'), findsOneWidget);
          expect(find.text('Cut'), findsOneWidget);
          expect(find.text('Ends at 85 kg'), findsOneWidget);
        });

        testWidgets('says why a goal is out of reach', (tester) async {
          await open(tester);
          await type(tester, 'plan-goal', '50');
          expect(find.textContaining('more than a year'), findsOneWidget);
          expect(inTile('plan-goal', '90.5 kg'), findsOneWidget);
        });
      });

      testWidgets('dismissing with unsaved edits asks to discard', (
        tester,
      ) async {
        await _open(
          tester,
          _host(theme: theme, repo: _FakeRoadmapRepository()),
        );
        await tester.tap(
          find.widgetWithIcon(IconButton, Icons.add_rounded).first,
        );
        await tester.pump();
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsOneWidget);
        await tester.tap(find.text('Keep editing'));
        await tester.pumpAndSettle();
        expect(find.text('Your roadmap'), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Discard changes'));
        await tester.pumpAndSettle();
        expect(find.text('Your roadmap'), findsNothing);
      });

      testWidgets('dismissing without edits closes immediately', (
        tester,
      ) async {
        await _open(
          tester,
          _host(theme: theme, repo: _FakeRoadmapRepository()),
        );
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsNothing);
        expect(find.text('Your roadmap'), findsNothing);
      });
    });
  }
}
