import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/components/weight_entry_dialog.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/application/tdee_providers.dart';
import 'package:herculex/features/nutrition/domain/diet_phase.dart';
import 'package:herculex/features/nutrition/domain/tdee_trend.dart';
import 'package:herculex/features/physique/application/physique_providers.dart';
import 'package:herculex/features/physique/application/physique_roadmap_suggestion_provider.dart';
import 'package:herculex/features/physique/domain/physique_roadmap.dart';
import 'package:herculex/features/physique/domain/physique_tempo_policy.dart';
import 'package:herculex/features/physique/domain/physique_tuning.dart';
import 'package:herculex/features/physique/domain/roadmap_draft_editor.dart';
import 'package:herculex/features/physique/presentation/dialogs/discard_changes_dialog.dart';
import 'package:herculex/features/physique/presentation/dialogs/reset_roadmap_dialog.dart';
import 'package:herculex/features/physique/presentation/physique_text.dart';
import 'package:herculex/features/physique/presentation/sheets/roadmap_start_sheet.dart';
import 'package:herculex/features/physique/presentation/widgets/phase_type_pill.dart';
import 'package:herculex/features/physique/presentation/widgets/restriction_notice.dart';
import 'package:herculex/features/physique/presentation/widgets/roadmap_phase_row.dart';
import 'package:herculex/features/physique/presentation/widgets/roadmap_plan_card.dart';
import 'package:herculex/features/physique/presentation/widgets/sheet_snackbar_scope.dart';

/// Review, reorder, resize, add and remove the phases of a roadmap, then
/// accept or save it (D-01). Writes roadmap rows only; calorie targets are
/// never touched here (D-02).
class RoadmapEditorSheet extends ConsumerStatefulWidget {
  const RoadmapEditorSheet({super.key, required this.goalId});

  final int goalId;

  static Future<void> show(BuildContext context, {required int goalId}) {
    return HxSheet.show<void>(
      context,
      builder: (_) =>
          SheetSnackBarScope(child: RoadmapEditorSheet(goalId: goalId)),
    );
  }

  @override
  ConsumerState<RoadmapEditorSheet> createState() => _RoadmapEditorSheetState();
}

class _RoadmapEditorSheetState extends ConsumerState<RoadmapEditorSheet> {
  List<RoadmapPhaseDraft>? _drafts;
  List<RoadmapPhaseDraft> _initial = const [];
  bool _picking = false;
  bool _saving = false;

  /// The start weight and pace picked here; null while they are as stored.
  double? _startKg;

  /// The day the picked start weight was on the scale. Null for a typed one,
  /// which has no day of its own.
  DateTime? _startedOn;
  RoadmapPace? _pace;

  bool get _dirty =>
      _drafts != null && (_startKg != null || !listEquals(_drafts, _initial));

  static DietPhase _phaseOf(String name) {
    for (final p in DietPhase.values) {
      if (p.name == name) return p;
    }
    return DietPhase.maintain;
  }

  /// Whole weeks the running phase has already been going; 0 for a proposal.
  int _elapsedWeeks = 0;
  DietPhase? _elapsedPhase;
  DateTime? _phaseStartedAt;
  bool _hasFinishedPhase = false;

  void _init(List<PhysiqueRoadmapPhaseData> rows) {
    final open = rows.where((r) => r.status != 'done').firstOrNull;
    final startedAt = open?.status == 'current' ? open?.startedAt : null;
    _elapsedPhase = open == null ? null : _phaseOf(open.phaseType);
    _phaseStartedAt = startedAt;
    _hasFinishedPhase = rows.any((r) => r.status == 'done');
    _elapsedWeeks = startedAt == null
        ? 0
        : ref.read(clockProvider).now().difference(startedAt).inDays ~/ 7;
    final drafts = [
      for (final r in rows)
        if (r.status != 'done')
          RoadmapPhaseDraft(
            phase: _phaseOf(r.phaseType),
            plannedWeeks: r.plannedWeeks,
            targetWeightKg: r.targetWeightKg,
            targetBfPercent: r.targetBfPercent,
            weeklyRateKg: r.weeklyRateKg,
            tempoCapped: r.tempoCapped,
          ),
    ];
    _drafts = drafts;
    _initial = drafts;
  }

  /// The weight the weeks still ahead are counted from; null when there is
  /// none. After a weigh-in from an earlier day that is today's: what has
  /// changed since then is already behind the member.
  double? _startWeight(PhysiqueGoalData goal) => _startedOn != null
      ? _todaysWeight(goal)
      : _startKg ?? _todaysWeight(goal);

  /// What the plan says it starts from: the picked weight, the one stored with
  /// the goal, or, for a phase that is only days old, today's.
  double? _shownStart(PhysiqueGoalData goal) =>
      _startKg ?? goal.startWeightKg ?? _todaysWeight(goal);

  double? _todaysWeight(PhysiqueGoalData goal) {
    final profileKg = ref.read(profileProvider).asData?.value?.weightKg;
    final kg = (profileKg != null && profileKg > 0)
        ? profileKg
        : goal.startWeightKg;
    return (kg != null && kg > 0) ? kg : null;
  }

  void _set(List<RoadmapPhaseDraft> next) => setState(() => _drafts = next);

  int get _maintenance =>
      ref.read(maintenanceKcalProvider) ??
      PhysiqueTuning.defaultMaintenanceKcal;

  /// Weeks of the first draft that are already behind the member. The
  /// repository keeps the running phase's start only when the first draft is
  /// still that phase, so the elapsed time applies only then.
  ///
  /// A typed start weight is where the phase began, not where the member is
  /// today, so then the whole phase counts. A weigh-in brings its own day.
  int _elapsedIn(List<RoadmapPhaseDraft> drafts) {
    final startedOn = _startedOn;
    if (startedOn != null) return _weeksSince(startedOn);
    return _startKg == null && drafts.firstOrNull?.phase == _elapsedPhase
        ? _elapsedWeeks
        : 0;
  }

  int _weeksSince(DateTime day) =>
      (TrendSeries.dayNumber(ref.read(clockProvider).now()) -
          TrendSeries.dayNumber(day)) ~/
      7;

  /// [drafts] with the pace and end weight each phase is saved with, so the
  /// sheet shows what the roadmap will say.
  List<RoadmapPhaseDraft> _projected(
    PhysiqueGoalData goal,
    List<RoadmapPhaseDraft> drafts,
  ) {
    final weight = _startWeight(goal);
    if (weight == null) return drafts;
    return RoadmapDraftEditor.retarget(
      drafts,
      startWeightKg: weight,
      goalTargetBfPercent: goal.targetBfPercent,
      maintenanceKcal: _maintenance,
      eligibility: ref.read(physiqueRoadmapEligibilityProvider(goal.id)),
      firstPhaseElapsedWeeks: _elapsedIn(drafts),
    );
  }

  /// [drafts] with phase [index] ending at [kg], or null when it cannot.
  List<RoadmapPhaseDraft>? _endingAt(
    PhysiqueGoalData goal,
    List<RoadmapPhaseDraft> drafts,
    int index,
    double kg,
  ) {
    final projected = _projected(goal, drafts);
    final from = index == 0
        ? _startWeight(goal)
        : projected[index - 1].targetWeightKg;
    if (from == null) return null;
    return RoadmapDraftEditor.pinPhaseEnd(
      projected,
      index,
      fromWeightKg: from,
      endWeightKg: kg,
      goalTargetBfPercent: goal.targetBfPercent,
      maintenanceKcal: _maintenance,
      eligibility: ref.read(physiqueRoadmapEligibilityProvider(goal.id)),
      elapsedWeeks: index == 0 ? _elapsedIn(drafts) : 0,
      pace: _shownPace(goal, projected),
    );
  }

  /// Where the plan ends: the last phase that moves the weight decides.
  double? _goalKg(List<RoadmapPhaseDraft> projected) =>
      projected.where((d) => d.phase.movesWeight).lastOrNull?.targetWeightKg;

  /// The picked pace, or the one the first moving phase runs at.
  RoadmapPace _shownPace(
    PhysiqueGoalData goal,
    List<RoadmapPhaseDraft> projected,
  ) {
    final picked = _pace;
    final at = projected.indexWhere((d) => d.phase.movesWeight);
    final from = at <= 0
        ? _startWeight(goal)
        : projected[at - 1].targetWeightKg;
    if (picked != null || at < 0 || from == null) {
      return picked ?? RoadmapPace.normal;
    }
    final phase = projected[at].phase;
    return PhysiqueTempoPolicy.paceOf(
      projected[at].weeklyRateKg,
      phase: phase,
      bodyweightKg: from,
      maintenanceKcal: _maintenance,
      maxDeltaKcalCap: phase == DietPhase.maingain
          ? ref
                .read(physiqueRoadmapEligibilityProvider(goal.id))
                .maxMaingainDeltaKcal
          : null,
    );
  }

  /// The drafts for a plan where one or more of the three choices changed.
  /// [elapsed] weeks of it are already behind the member.
  List<RoadmapPhaseDraft>? _planned(
    PhysiqueGoalData goal, {
    required double from,
    required double to,
    required RoadmapPace pace,
    required int elapsed,
    required bool keepsStart,
  }) => RoadmapDraftEditor.plan(
    _projected(goal, _drafts!),
    startWeightKg: from,
    goalWeightKg: to,
    pace: pace,
    goalTargetBfPercent: goal.targetBfPercent,
    maintenanceKcal: _maintenance,
    eligibility: ref.read(physiqueRoadmapEligibilityProvider(goal.id)),
    firstPhaseElapsedWeeks: elapsed,
    keepsStart: keepsStart,
  );

  void _replan(
    PhysiqueGoalData goal, {
    RoadmapStart? start,
    double? goalKg,
    RoadmapPace? pace,
  }) {
    final projected = _projected(goal, _drafts!);
    final startedOn = start == null ? _startedOn : start.on;
    final from = start == null
        ? _startWeight(goal)
        : start.on == null
        ? start.kg
        : _todaysWeight(goal);
    final to = goalKg ?? _goalKg(projected);
    if (from == null) return;
    final elapsed = start == null
        ? _elapsedIn(_drafts!)
        : startedOn == null
        ? 0
        : _weeksSince(startedOn);
    final next = to == null
        ? _drafts
        : _planned(
            goal,
            from: from,
            to: to,
            pace: pace ?? _shownPace(goal, projected),
            elapsed: elapsed,
            keepsStart: startedOn != null,
          );
    // A phase lasts a year at most, so one that began long ago can run out of
    // weeks before it gets to the goal.
    final cutShort =
        next != null &&
        to != null &&
        startedOn != null &&
        ((_goalKg(next) ?? to) - to).abs() >= 0.05;
    if (next == null || cutShort) {
      AppNotice.show(
        context,
        cutShort
            ? 'With that start the phase takes more than a year. Start from '
                  'where you are now.'
            : _whyNoPlan(goal, from: from, to: to!),
        kind: AppNoticeKind.info,
      );
      return;
    }
    setState(() {
      if (start != null) {
        _startKg = start.kg;
        _startedOn = start.on;
      }
      _pace = pace ?? _pace;
      _drafts = next;
    });
  }

  String _whyNoPlan(
    PhysiqueGoalData goal, {
    required double from,
    required double to,
  }) {
    if ((from - to).abs() < 0.05) return 'That is the weight you start from.';
    final needed = to < from ? DietPhase.cut : DietPhase.bulk;
    final moving = _drafts!.where((d) => d.phase.movesWeight);
    if (moving.length > 1 &&
        (moving.last.phase == DietPhase.cut) != (to < from)) {
      return 'Your last phase runs the other way. Change or remove it below '
          'first.';
    }
    if (!ref.read(physiqueRoadmapEligibilityProvider(goal.id)).allows(needed)) {
      return 'That needs a ${needed.label.toLowerCase()}, which is not open '
          'to you right now.';
    }
    return 'That takes more than a year at this pace. Pick a faster one or a '
        'closer goal.';
  }

  Future<void> _editStart(PhysiqueGoalData goal) async {
    final now = ref.read(clockProvider).now();
    final midnight = DateTime(now.year, now.month, now.day);
    final today = _todaysWeight(goal);
    // After a finished phase the roadmap's first day is no longer up for
    // change; the phase that runs now has its own.
    final logs = _hasFinishedPhase
        ? const <WeightLog>[]
        : ref.read(physiqueWeightLogsProvider).asData?.value ?? const [];
    final first = logs.firstOrNull;
    final start = await RoadmapStartSheet.show(
      context,
      format: ref.read(weightFormatProvider),
      first: first == null || !first.date.isBefore(midnight)
          ? null
          : (kg: first.kg, on: first.date),
      now: today == null ? null : (kg: today, on: midnight),
      shownKg: _shownStart(goal),
    );
    if (start != null && mounted) _replan(goal, start: start);
  }

  Future<void> _editGoal(PhysiqueGoalData goal) async {
    final entry = await WeightEntryDialog.show(
      context,
      title: 'Goal weight',
      message: 'Where you want to end up.',
      format: ref.read(weightFormatProvider),
      initialKg:
          _goalKg(_projected(goal, _drafts!)) ??
          ref.read(profileProvider).asData?.value?.targetWeightKg,
    );
    final kg = entry?.kg;
    if (kg != null && mounted) _replan(goal, goalKg: kg);
  }

  Widget _planCard(PhysiqueGoalData goal, List<RoadmapPhaseDraft> projected) {
    final last = projected.lastIndexWhere((d) => d.phase.movesWeight);
    final moving = projected.where((d) => d.phase.movesWeight).firstOrNull;
    final weeks = projected
        .take(last + 1)
        .fold(0, (sum, d) => sum + d.plannedWeeks);
    final running = projected.firstOrNull?.phase == _elapsedPhase;
    final startsOn =
        _startedOn ??
        (running ? _phaseStartedAt : null) ??
        ref.read(clockProvider).now();
    return RoadmapPlanCard(
      startKg: _shownStart(goal)!,
      goalKg: _goalKg(projected),
      pace: _shownPace(goal, projected),
      weeklyKg: moving?.weeklyRateKg,
      weeks: weeks,
      weeksBehind: _elapsedIn(projected),
      endsOn: DateTime(startsOn.year, startsOn.month, startsOn.day + weeks * 7),
      isCut: moving?.phase == DietPhase.cut,
      format: ref.read(weightFormatProvider),
      onEditStart: () => _editStart(goal),
      onEditGoal: () => _editGoal(goal),
      onPace: (pace) => _replan(goal, pace: pace),
    );
  }

  /// The target weight from the profile, when the roadmap could end there but
  /// does not.
  double? _ownTarget(PhysiqueGoalData goal, List<RoadmapPhaseDraft> projected) {
    final kg = ref.watch(profileProvider).asData?.value?.targetWeightKg;
    final from = _startWeight(goal);
    final end = _goalKg(projected);
    if (kg == null || from == null || end == null) return null;
    if ((end - kg).abs() < 0.05) return null;
    final reachable = _planned(
      goal,
      from: from,
      to: kg,
      pace: _shownPace(goal, projected),
      elapsed: _elapsedIn(_drafts!),
      keepsStart: _startedOn != null,
    );
    return reachable == null ? null : kg;
  }

  Future<void> _editEnd(PhysiqueGoalData goal, int index) async {
    final drafts = _drafts!;
    final format = ref.read(weightFormatProvider);
    final phase = drafts[index].phase;
    final projected = _projected(goal, drafts);
    final entry = await WeightEntryDialog.show(
      context,
      title: '${phase.label}: end weight',
      message: 'The phase gets as long as a safe pace needs.',
      format: format,
      initialKg: projected[index].targetWeightKg,
    );
    final kg = entry?.kg;
    if (kg == null || !mounted) return;
    final ending = _endingAt(goal, drafts, index, kg);
    if (ending != null) return _set(ending);
    final from = index == 0
        ? _startWeight(goal)
        : projected[index - 1].targetWeightKg;
    final isLoss = phase == DietPhase.cut;
    final wrongWay = from == null || (isLoss ? kg >= from : kg <= from);
    AppNotice.show(
      context,
      wrongWay
          ? 'This phase starts at ${from == null ? 'an unknown weight' : format.format(from)}, '
                'so it has to end ${isLoss ? 'lower' : 'higher'}.'
          : 'That takes more than a year at a safe pace. Split it into two '
                'phases.',
      kind: AppNoticeKind.info,
    );
  }

  void _move(int index, int delta) {
    final drafts = _drafts!;
    final target = index + delta;
    if (target < 0 || target >= drafts.length) return;
    // reorder() takes ReorderableListView indices, where moving down is +1.
    _set(
      RoadmapDraftEditor.reorder(
        drafts,
        index,
        delta > 0 ? target + 1 : target,
      ),
    );
  }

  void _resize(int index, int delta) {
    final drafts = _drafts!;
    _set(
      RoadmapDraftEditor.resize(
        drafts,
        index,
        drafts[index].plannedWeeks + delta,
      ),
    );
  }

  void _remove(int index) {
    final drafts = _drafts!;
    if (drafts.length <= 1) return;
    final removed = drafts[index];
    _set(RoadmapDraftEditor.remove(drafts, index));
    final notices = AppNotice.of(context);
    notices.show(
      'Phase removed',
      actionLabel: 'Undo',
      onAction: () {
        if (!mounted) return;
        final current = [..._drafts!];
        current.insert(index.clamp(0, current.length), removed);
        _set(current);
      },
    );
  }

  void _add(DietPhase phase, PhysiqueGoalData goal) {
    final eligibility = ref.read(physiqueRoadmapEligibilityProvider(goal.id));
    final added = RoadmapDraftEditor.add(_drafts!, phase, eligibility);
    // A phase that can reach the member's own target weight ends there.
    final own = ref.read(profileProvider).asData?.value?.targetWeightKg;
    final ending = own == null || !phase.movesWeight
        ? null
        : _endingAt(goal, added, added.length - 1, own);
    setState(() {
      _drafts = ending ?? added;
      _picking = false;
    });
  }

  Future<void> _reset() async {
    final suggestion = ref.read(
      physiqueRoadmapSuggestionProvider(widget.goalId),
    );
    if (suggestion == null) return;
    final ok = await ResetRoadmapDialog.show(context);
    if (ok == true && mounted) {
      setState(() {
        _drafts = [...suggestion.phases];
        _picking = false;
      });
    }
  }

  Future<void> _save(PhysiqueGoalData goal) async {
    final drafts = _drafts;
    if (drafts == null || drafts.isEmpty || _saving) return;
    setState(() => _saving = true);
    final out = _projected(goal, drafts);
    try {
      await ref
          .read(physiqueRoadmapRepositoryProvider)
          .replaceRoadmap(
            goal.id,
            out,
            accept: goal.roadmapAcceptedAt == null,
            // Kept from the first save on, so the plan stops moving its start
            // with every new weigh-in.
            startWeightKg:
                _startKg ??
                (goal.startWeightKg == null ? _shownStart(goal) : null),
            startedAt: _startedOn,
          );
    } on Object {
      if (!mounted) return;
      setState(() => _saving = false);
      AppNotice.show(
        context,
        "We couldn't save your roadmap. Try again.",
        kind: AppNoticeKind.error,
      );
      return;
    }
    if (!mounted) return;
    Haptics.light();
    Navigator.of(context).pop();
  }

  Future<void> _onPopBlocked() async {
    final discard = await DiscardChangesDialog.show(context);
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final goalId = widget.goalId;
    final goal = ref.watch(physiqueGoalProvider(goalId)).asData?.value;
    final phases = ref.watch(physiqueRoadmapPhasesProvider(goalId)).asData;
    if (_drafts == null && phases != null) _init(phases.value);
    final drafts = _drafts;
    final eligibility = ref.watch(physiqueRoadmapEligibilityProvider(goalId));
    final suggestion = ref.watch(physiqueRoadmapSuggestionProvider(goalId));
    final accepting = goal != null && goal.roadmapAcceptedAt == null;
    final hasWeight = goal != null && _startWeight(goal) != null;
    final hx = context.hx;
    final weightFormat = ref.watch(weightFormatProvider);
    ref.watch(maintenanceKcalProvider);
    ref.watch(physiqueWeightLogsProvider);
    final projected = goal == null || drafts == null
        ? drafts
        : _projected(goal, drafts);
    final own = goal == null || projected == null
        ? null
        : _ownTarget(goal, projected);

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onPopBlocked();
      },
      child: HxSheet(
        title: 'Your roadmap',
        subtitle:
            'You decide where you start, where you end and how fast. Nothing '
            'changes your calories until you set targets.',
        initialSize: 0.85,
        pinnedBottom: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed:
                (goal == null || drafts == null || drafts.isEmpty || _saving)
                ? null
                : () => _save(goal),
            child: Text(accepting ? 'Accept roadmap' : 'Save roadmap'),
          ),
        ),
        child: drafts == null
            ? const Padding(
                padding: EdgeInsets.all(HxSpace.x8),
                child: Center(child: CircularProgressIndicator.adaptive()),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RestrictionNoticeList(
                    eligibility: eligibility,
                    onAddAge: () => context.push(AppRoutes.profile),
                    onLogMeasurements: () =>
                        context.push(AppRoutes.measurements),
                  ),
                  if (eligibility.reasons.isNotEmpty)
                    const SizedBox(height: HxSpace.x4),
                  if (hasWeight && projected != null) ...[
                    _planCard(goal, projected),
                    if (own != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => _replan(goal, goalKg: own),
                          icon: const Icon(Icons.flag_outlined, size: 18),
                          label: Text(
                            'End at your target weight, '
                            '${weightFormat.format(own)}',
                          ),
                        ),
                      ),
                    const SizedBox(height: HxSpace.x5),
                    Text(
                      'Phases',
                      style: PhysiqueText.bodyStrong(
                        context,
                        color: hx.onSurface,
                      ),
                    ),
                    const SizedBox(height: HxSpace.x2),
                  ],
                  ReorderableListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    itemCount: drafts.length,
                    // onReorderItem hands over an already adjusted index;
                    // the editor expects the raw ReorderableListView one.
                    onReorderItem: (o, n) => _set(
                      RoadmapDraftEditor.reorder(drafts, o, n > o ? n + 1 : n),
                    ),
                    itemBuilder: (context, i) => RoadmapPhaseRow(
                      key: ObjectKey(drafts[i]),
                      index: i,
                      count: drafts.length,
                      draft: drafts[i],
                      endWeight: !hasWeight || projected == null
                          ? null
                          : projected[i].targetWeightKg == null
                          ? null
                          : weightFormat.format(projected[i].targetWeightKg!),
                      onEditEnd: hasWeight && drafts[i].phase.movesWeight
                          ? () => _editEnd(goal, i)
                          : null,
                      onMove: (d) => _move(i, d),
                      onResize: (d) => _resize(i, d),
                      onRemove: () => _remove(i),
                    ),
                  ),
                  const SizedBox(height: HxSpace.x4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: hasWeight
                          ? () => setState(() => _picking = !_picking)
                          : null,
                      child: const Text('Add phase'),
                    ),
                  ),
                  if (!hasWeight && goal != null) ...[
                    const SizedBox(height: HxSpace.x2),
                    Text(
                      'Add your weight in Profile to add phases.',
                      style: PhysiqueText.label(context, color: hx.secondary),
                    ),
                  ],
                  if (_picking) ...[
                    const SizedBox(height: HxSpace.x3),
                    Wrap(
                      spacing: HxSpace.x2,
                      runSpacing: HxSpace.x2,
                      children: [
                        for (final p in DietPhase.values)
                          PhaseTypePill(
                            phase: p,
                            onTap: eligibility.allows(p)
                                ? () => _add(p, goal!)
                                : null,
                          ),
                      ],
                    ),
                  ],
                  if (suggestion != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: _reset,
                        child: const Text('Reset to suggestion'),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
