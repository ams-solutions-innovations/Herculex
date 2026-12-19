// "Apply to workout" on the Sleep page: a lighter-session suggestion gets a
// button, a sheet shows each exercise before and after, confirming changes
// today's set count with a short swap, and Undo puts it back. Reduce Motion
// shows the end state at once.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/programs/application/lighter_session.dart';
import 'package:herculex/features/programs/data/weekly_adaptation_repository.dart';
import 'package:herculex/features/programs/domain/recovery_adjustment.dart';
import 'package:herculex/features/programs/domain/weekly_adaptation_engine.dart';
import 'package:herculex/features/sleep/application/sleep_apply_to_workout.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_apply_to_workout.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_sets_swap.dart';

const _before = RecoveryAdjustmentState(
  scheduleId: 7,
  sessionName: 'Lower',
  workingSets: 8,
  canAdjust: true,
);

const _after = RecoveryAdjustmentState(
  scheduleId: 7,
  sessionName: 'Lower',
  workingSets: 5,
  canAdjust: true,
  appliedProposalId: 1,
);

final _preview = LighterSessionPreview(
  proposal: StoredAdaptationProposal(
    id: 1,
    sourceScheduleId: 7,
    proposal: AdaptationProposal(
      trigger: AdaptationTrigger.lowRecovery,
      weekStart: DateTime(2026, 12, 14),
      reason: 'Good sleep, but short: fewer sets today',
      changes: const [],
      uncoveredVolume: const {},
      inputFingerprint: 'x',
    ),
  ),
  changes: const [
    AdaptationRowChange(name: 'Squat', before: 4, after: 2),
    AdaptationRowChange(name: 'Leg extension', before: 4, after: 3),
  ],
  before: 8,
  after: 5,
);

SleepWeightliftingImpact _impact(double factor) => SleepWeightliftingImpact(
  readinessLevel: factor < 1
      ? LiftingReadinessLevel.cautious
      : LiftingReadinessLevel.normal,
  volumeFactor: factor,
  strengthCapacityPercent: 95,
  maxRecommendedRpe: 8,
  statusBadge: 'LIGHTER TODAY',
  headline: 'Good sleep, but short: fewer sets today',
  alertnessExplanation: '',
  muscleRepairExplanation: '',
  tacticalTips: const [],
);

/// The state the card reads, standing in for the database.
final _state = StateProvider<RecoveryAdjustmentState?>((ref) => _before);

class _FakeController implements LighterSessionController {
  _FakeController(this._ref, {this.offered, this.confirmThrows});

  final Ref _ref;

  /// What a preview returns; null means "nothing to trim".
  final LighterSessionPreview? offered;
  final Object? confirmThrows;
  int previews = 0;
  int applied = 0;
  int undone = 0;

  @override
  Future<LighterSessionPreview?> preview(
    RecoveryAdjustmentState state, {
    required double volumeFactor,
    required String reason,
  }) async {
    previews++;
    return offered;
  }

  @override
  Future<void> apply(LighterSessionPreview preview) async {
    if (confirmThrows != null) throw confirmThrows!;
    applied++;
    _ref.read(_state.notifier).state = _after;
  }

  @override
  Future<void> undo(RecoveryAdjustmentState state) async {
    undone++;
    _ref.read(_state.notifier).state = _before;
  }
}

late _FakeController _controller;

Widget _card({
  required double factor,
  bool reduceMotion = false,
  LighterSessionPreview? offered,
  Object? confirmThrows,
  RecoveryAdjustmentState? start = _before,
}) => ProviderScope(
  overrides: [
    _state.overrideWith((ref) => start),
    sleepWorkoutAdjustmentProvider.overrideWith(
      (ref) async => ref.watch(_state),
    ),
    lighterSessionControllerProvider.overrideWith(
      (ref) => _controller = _FakeController(
        ref,
        offered: offered,
        confirmThrows: confirmThrows,
      ),
    ),
  ],
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: Scaffold(body: SleepApplyToWorkout(impact: _impact(factor))),
    ),
  ),
);

void main() {
  final haptics = <String>[];

  setUp(() {
    haptics.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String);
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('when the button shows', () {
    testWidgets(
      'a lighter-session suggestion offers Apply on today\'s session',
      (tester) async {
        await tester.pumpWidget(_card(factor: 0.85));
        await tester.pump();

        expect(find.text('Lower'), findsOneWidget);
        expect(find.text('8 sets'), findsOneWidget);
        expect(find.text('Apply'), findsOneWidget);
      },
    );

    testWidgets('no lighter session is suggested, so nothing shows', (
      tester,
    ) async {
      await tester.pumpWidget(_card(factor: 1.0));
      await tester.pump();

      expect(find.text('Apply'), findsNothing);
      expect(find.byType(SleepSetsSwap), findsNothing);
    });

    testWidgets('nothing is planned today, so nothing shows', (tester) async {
      await tester.pumpWidget(_card(factor: 0.75, start: null));
      await tester.pump();

      expect(find.text('Apply'), findsNothing);
    });

    testWidgets('a session already started cannot be changed', (tester) async {
      await tester.pumpWidget(
        _card(
          factor: 0.75,
          start: const RecoveryAdjustmentState(
            scheduleId: 7,
            sessionName: 'Lower',
            workingSets: 8,
            canAdjust: false,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Apply'), findsNothing);
    });

    testWidgets('an applied change still shows, so it can be undone', (
      tester,
    ) async {
      await tester.pumpWidget(_card(factor: 1.0, start: _after));
      await tester.pump();

      expect(find.text('Lower · lighter today'), findsOneWidget);
      expect(find.text('5 sets'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
    });
  });

  group('the confirmation', () {
    testWidgets(
      'lists each exercise before and after, and writes nothing yet',
      (tester) async {
        await tester.pumpWidget(_card(factor: 0.85, offered: _preview));
        await tester.pump();
        await tester.tap(find.text('Apply'));
        await tester.pumpAndSettle();

        expect(find.text('Lighter session today?'), findsOneWidget);
        expect(find.text('Squat'), findsOneWidget);
        expect(find.text('4 → 2'), findsOneWidget);
        expect(find.text('Leg extension'), findsOneWidget);
        expect(find.text('4 → 3'), findsOneWidget);
        expect(find.text('8 sets → 5 sets'), findsOneWidget);
        expect(
          find.textContaining('program and templates stay'),
          findsOneWidget,
        );
        expect(_controller.applied, 0);
      },
    );

    testWidgets('"Not now" leaves the session as it was', (tester) async {
      await tester.pumpWidget(_card(factor: 0.85, offered: _preview));
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      expect(find.text('Lighter session today?'), findsNothing);
      expect(_controller.applied, 0);
      expect(find.text('8 sets'), findsOneWidget);
      expect(find.text('Apply'), findsOneWidget);
    });

    testWidgets('with nothing to trim there is no sheet', (tester) async {
      await tester.pumpWidget(_card(factor: 0.85));
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(_controller.previews, 1);
      expect(find.text('Lighter session today?'), findsNothing);
      expect(find.text('Apply'), findsOneWidget);
    });

    testWidgets('a plan that moved on says so and stays open', (tester) async {
      await tester.pumpWidget(
        _card(
          factor: 0.85,
          offered: _preview,
          confirmThrows: const AdaptationStaleException(),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      await tester.tap(find.text("Apply to today's workout"));
      await tester.pumpAndSettle();

      expect(find.textContaining('plan or recovery changed'), findsOneWidget);
      expect(find.text('Lighter session today?'), findsOneWidget);
      expect(_controller.applied, 0);
    });
  });

  group('applying', () {
    testWidgets('swaps 8 sets for 5, with a haptic on the save', (
      tester,
    ) async {
      await tester.pumpWidget(_card(factor: 0.85, offered: _preview));
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      await tester.tap(find.text("Apply to today's workout"));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 100));

      expect(_controller.applied, 1);
      // Part-way: the old count is leaving and the new one arriving.
      expect(find.text('8 sets'), findsOneWidget);
      expect(find.text('5 sets'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.text('8 sets'), findsNothing);
      expect(find.text('5 sets'), findsOneWidget);
      expect(find.text('Lower · lighter today'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      expect(haptics, ['HapticFeedbackType.mediumImpact']);
    });

    testWidgets('with Reduce Motion the end state is there at once', (
      tester,
    ) async {
      await tester.pumpWidget(
        _card(factor: 0.85, offered: _preview, reduceMotion: true),
      );
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      await tester.tap(find.text("Apply to today's workout"));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('8 sets'), findsNothing);
      expect(find.text('5 sets'), findsOneWidget);
    });
  });

  group('undo', () {
    testWidgets('puts the sets back, and Apply returns', (tester) async {
      await tester.pumpWidget(_card(factor: 0.85, start: _after));
      await tester.pump();

      await tester.tap(find.text('Undo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(_controller.undone, 1);
      expect(find.text('8 sets'), findsOneWidget);
      expect(find.text('5 sets'), findsNothing);
      expect(find.text('Apply'), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
      expect(haptics, ['HapticFeedbackType.mediumImpact']);
    });

    testWidgets('with Reduce Motion the sets are back at once', (tester) async {
      await tester.pumpWidget(
        _card(factor: 0.85, start: _after, reduceMotion: true),
      );
      await tester.pump();

      await tester.tap(find.text('Undo'));
      await tester.pump();
      await tester.pump();

      expect(find.text('5 sets'), findsNothing);
      expect(find.text('8 sets'), findsOneWidget);
    });
  });

  group('the swap', () {
    Widget swap({required int from, required int to, bool reduced = false}) =>
        MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: SleepSetsSwap(from: from, to: to),
            ),
          ),
        );

    testWidgets('plays 4 sets to 3 in under half a second', (tester) async {
      await tester.pumpWidget(swap(from: 4, to: 3));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('4 sets'), findsOneWidget);
      expect(find.text('3 sets'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('4 sets'), findsNothing);
      expect(find.text('3 sets'), findsOneWidget);
    });

    testWidgets('only a transform and an opacity move', (tester) async {
      await tester.pumpWidget(swap(from: 4, to: 3));
      await tester.pump();
      final size = tester.getSize(find.byType(SleepSetsSwap));

      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.getSize(find.byType(SleepSetsSwap)), size);
      expect(
        find.descendant(
          of: find.byType(SleepSetsSwap),
          matching: find.byType(Opacity),
        ),
        findsWidgets,
      );
    });

    testWidgets('Reduce Motion shows 3 sets at once', (tester) async {
      await tester.pumpWidget(swap(from: 4, to: 3, reduced: true));
      await tester.pump();

      expect(find.text('4 sets'), findsNothing);
      expect(find.text('3 sets'), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('no change, no animation', (tester) async {
      await tester.pumpWidget(swap(from: 3, to: 3));
      await tester.pump();

      expect(find.text('3 sets'), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });

    test('says "1 set" for one', () {
      expect(SleepSetsSwap.label(1), '1 set');
      expect(SleepSetsSwap.label(0), '0 sets');
    });
  });
}
