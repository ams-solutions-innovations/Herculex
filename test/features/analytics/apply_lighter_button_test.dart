// "Make it lighter" on Insights' Today's call: the same confirm sheet, with the
// real sets before and after, and the same undoable change as the Sleep page's
// Apply. It is offered only for a planned program session that has not started;
// anything else keeps the old "Open workout" button.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_action_button.dart';
import 'package:herculex/features/programs/application/lighter_session.dart';
import 'package:herculex/features/programs/data/weekly_adaptation_repository.dart';
import 'package:herculex/features/programs/domain/recovery_adjustment.dart';
import 'package:herculex/features/programs/domain/weekly_adaptation_engine.dart';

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

const _started = RecoveryAdjustmentState(
  scheduleId: 7,
  sessionName: 'Lower',
  workingSets: 8,
  canAdjust: false,
);

const _reason = 'Legs are 47% recovered, so today gets fewer sets.';

const _action = ApplyLighter(
  'Make it lighter',
  scheduleId: 7,
  volumeFactor: 0.75,
  reason: _reason,
  fallback: OpenPlanned('Open workout', scheduleId: 7),
);

final _preview = LighterSessionPreview(
  proposal: StoredAdaptationProposal(
    id: 1,
    sourceScheduleId: 7,
    proposal: AdaptationProposal(
      trigger: AdaptationTrigger.lowRecovery,
      weekStart: DateTime(2026, 12, 14),
      reason: _reason,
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

/// The state the button reads, standing in for the database.
final _state = StateProvider<RecoveryAdjustmentState?>((ref) => _before);

class _FakeController implements LighterSessionController {
  _FakeController(this._ref, {this.offered, this.confirmThrows});

  final Ref _ref;
  final LighterSessionPreview? offered;
  final Object? confirmThrows;
  int previews = 0;
  double? askedFactor;
  String? askedReason;
  int applied = 0;
  int undone = 0;

  @override
  Future<LighterSessionPreview?> preview(
    RecoveryAdjustmentState state, {
    required double volumeFactor,
    required String reason,
  }) async {
    previews++;
    askedFactor = volumeFactor;
    askedReason = reason;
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

Widget _button({
  RecoveryAdjustmentState? start = _before,
  LighterSessionPreview? offered,
  Object? confirmThrows,
}) => ProviderScope(
  overrides: [
    _state.overrideWith((ref) => start),
    lighterSessionStateProvider.overrideWith(
      (ref, scheduleId) async => ref.watch(_state),
    ),
    lighterSessionControllerProvider.overrideWith(
      (ref) => _controller = _FakeController(
        ref,
        offered: offered,
        confirmThrows: confirmThrows,
      ),
    ),
  ],
  child: MaterialApp(
    theme: AppTheme.darkTheme,
    home: const Scaffold(body: BriefActionButton(action: _action)),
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
    testWidgets('a planned session that has not started can be made lighter', (
      tester,
    ) async {
      await tester.pumpWidget(_button());
      await tester.pump();

      expect(find.text('Make it lighter'), findsOneWidget);
      expect(find.text('Open workout'), findsNothing);
    });

    testWidgets('while it loads, the same button waits, disabled', (
      tester,
    ) async {
      await tester.pumpWidget(_button());

      expect(find.text('Make it lighter'), findsOneWidget);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
    });

    testWidgets('a session that belongs to no program just opens the workout', (
      tester,
    ) async {
      await tester.pumpWidget(_button(start: null));
      await tester.pump();

      expect(find.text('Make it lighter'), findsNothing);
      expect(find.text('Open workout'), findsOneWidget);
    });

    testWidgets('a session that has started just opens the workout', (
      tester,
    ) async {
      await tester.pumpWidget(_button(start: _started));
      await tester.pump();

      expect(find.text('Make it lighter'), findsNothing);
      expect(find.text('Open workout'), findsOneWidget);
    });

    testWidgets('a change already in force offers to undo it', (tester) async {
      await tester.pumpWidget(_button(start: _after));
      await tester.pump();

      expect(find.text('Undo lighter session'), findsOneWidget);
      expect(find.text('Make it lighter'), findsNothing);
    });
  });

  group('the confirmation', () {
    testWidgets('asks for the call\'s factor and reason, and writes nothing', (
      tester,
    ) async {
      await tester.pumpWidget(_button(offered: _preview));
      await tester.pump();
      await tester.tap(find.text('Make it lighter'));
      await tester.pumpAndSettle();

      expect(_controller.askedFactor, 0.75);
      expect(_controller.askedReason, _reason);
      expect(find.text('Lighter session today?'), findsOneWidget);
      expect(find.text('Squat'), findsOneWidget);
      expect(find.text('4 → 2'), findsOneWidget);
      expect(find.text('Leg extension'), findsOneWidget);
      expect(find.text('4 → 3'), findsOneWidget);
      expect(find.text('8 sets → 5 sets'), findsOneWidget);
      expect(_controller.applied, 0);
    });

    testWidgets('confirming changes today\'s session once', (tester) async {
      await tester.pumpWidget(_button(offered: _preview));
      await tester.pump();
      await tester.tap(find.text('Make it lighter'));
      await tester.pumpAndSettle();

      await tester.tap(find.text("Apply to today's workout"));
      await tester.pumpAndSettle();

      expect(_controller.applied, 1);
      expect(find.text('Lighter session today?'), findsNothing);
      expect(find.text('Undo lighter session'), findsOneWidget);
      expect(haptics, isNotEmpty);
    });

    testWidgets('"Not now" leaves the session as it was', (tester) async {
      await tester.pumpWidget(_button(offered: _preview));
      await tester.pump();
      await tester.tap(find.text('Make it lighter'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      expect(_controller.applied, 0);
      expect(find.text('Make it lighter'), findsOneWidget);
    });

    testWidgets('with nothing to trim there is no sheet', (tester) async {
      await tester.pumpWidget(_button());
      await tester.pump();
      await tester.tap(find.text('Make it lighter'));
      await tester.pumpAndSettle();

      expect(_controller.previews, 1);
      expect(find.text('Lighter session today?'), findsNothing);
      expect(find.text('Make it lighter'), findsOneWidget);
      expect(_controller.applied, 0);
    });

    testWidgets('a plan that moved on is said, and the button stays', (
      tester,
    ) async {
      await tester.pumpWidget(
        _button(
          offered: _preview,
          confirmThrows: const AdaptationStaleException(),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Make it lighter'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Apply to today's workout"));
      await tester.pumpAndSettle();

      expect(find.text('Lighter session today?'), findsOneWidget);
      expect(
        find.text(const AdaptationStaleException().toString()),
        findsOneWidget,
      );
      expect(_controller.applied, 0);
    });
  });

  group('undo', () {
    testWidgets('puts the sets back and offers the change again', (
      tester,
    ) async {
      await tester.pumpWidget(_button(start: _after));
      await tester.pump();

      await tester.tap(find.text('Undo lighter session'));
      await tester.pumpAndSettle();

      expect(_controller.undone, 1);
      expect(find.text('Make it lighter'), findsOneWidget);
    });
  });
}
