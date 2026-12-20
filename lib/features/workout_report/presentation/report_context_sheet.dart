import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workout_report/data/workout_report_journal.dart';
import 'package:herculex/features/workout_report/domain/workout_report.dart';

/// Ask only when a prescribed program exercise still has uncompleted work.
Future<void> askReasonForSkippedProgramSets(
  BuildContext context,
  WidgetRef ref,
  int sessionId,
) async {
  final db = ref.read(appDatabaseProvider);
  final journal = WorkoutReportJournal(db, ref.read(clockProvider));
  final exercises =
      await (db.select(db.workoutExercises)..where(
            (e) =>
                e.sessionId.equals(sessionId) &
                e.programExerciseSlotId.isNotNull() &
                e.deletedAt.isNull(),
          ))
          .get();
  if (exercises.isEmpty || !context.mounted) return;
  final sets =
      await (db.select(db.setEntries)..where(
            (s) =>
                s.workoutExerciseId.isIn(exercises.map((e) => e.id)) &
                s.isCompleted.equals(false) &
                s.isWarmup.equals(false) &
                s.deletedAt.isNull(),
          ))
          .get();
  if (sets.isEmpty || !context.mounted) return;
  final reason = await showReportReasonSheet(context);
  if (reason != null) {
    await journal.record(sessionId, 'skip_sets', {
      'setIds': sets.map((s) => s.id).toList(),
    }, reason: reason.name);
  }
}

Future<ReportReason?> showReportReasonSheet(
  BuildContext context,
) => showModalBottomSheet<ReportReason>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Reason for this change',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Optional. Helps your training report understand the adjustment.',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 12),
            for (final reason in ReportReason.values)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 2,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _reasonIcon(reason),
                    size: 18,
                    color: colors.primary,
                  ),
                ),
                title: Text(
                  _reasonText(reason),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                onTap: () => Navigator.pop(context, reason),
              ),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Skip'),
              ),
            ),
          ],
        ),
      ),
    );
  },
);

/// [showReason]: only ask "Why did you change the workout?" when the workout
/// really deviated from a plan or template the user started. Never for
/// imported or Health workouts, which have no plan to deviate from.
Future<ReportContext?> showReportContextSheet(
  BuildContext context,
  ReportContext initial, {
  required bool showReason,
}) => showModalBottomSheet<ReportContext>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _ContextSheet(initial: initial, showReason: showReason),
);

class _ContextSheet extends StatefulWidget {
  const _ContextSheet({required this.initial, required this.showReason});
  final ReportContext initial;
  final bool showReason;

  @override
  State<_ContextSheet> createState() => _ContextSheetState();
}

class _ContextSheetState extends State<_ContextSheet> {
  // Null everywhere means "not answered": nothing is preselected.
  late ReportReason? reason = widget.initial.reason;
  late bool? ate = widget.initial.ateBefore;
  late bool? stress = widget.initial.stressed;
  late bool? fatigue = widget.initial.unusualFatigue;
  late bool? pain = widget.initial.pain;
  late bool? technique = widget.initial.techniqueChanged;

  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        32 +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Session context',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Optional factors that refine your workout insights.',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 18),

          if (widget.showReason) ...[
            Text(
              'Why did you change the workout?',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            // Two even columns, so no chip is wider than its neighbour.
            LayoutBuilder(
              builder: (context, box) {
                final width = (box.maxWidth - _gap) / 2;
                return Wrap(
                  spacing: _gap,
                  runSpacing: _gap,
                  children: [
                    for (final value in ReportReason.values)
                      SizedBox(
                        width: width,
                        child: _OptionTile(
                          icon: _reasonIcon(value),
                          label: _reasonText(value),
                          selected: reason == value,
                          onTap: () => setState(
                            () => reason = reason == value ? null : value,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
          ],

          _answerCard(
            context,
            icon: Icons.restaurant_outlined,
            label: 'Did you eat before training?',
            value: ate,
            assign: (v) => ate = v,
          ),
          _answerCard(
            context,
            icon: Icons.psychology_outlined,
            label: 'Unusual stress before training?',
            value: stress,
            assign: (v) => stress = v,
          ),
          _answerCard(
            context,
            icon: Icons.battery_alert_outlined,
            label: 'Unusual fatigue before training?',
            value: fatigue,
            assign: (v) => fatigue = v,
          ),
          _answerCard(
            context,
            icon: Icons.healing_outlined,
            label: 'Did a movement cause pain?',
            value: pain,
            assign: (v) => pain = v,
          ),
          _answerCard(
            context,
            icon: Icons.fitness_center_outlined,
            label: 'Did technique or range of motion change?',
            value: technique,
            assign: (v) => technique = v,
          ),

          const SizedBox(height: 20),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: () => Navigator.pop(
                context,
                ReportContext(
                  reason: widget.showReason ? reason : widget.initial.reason,
                  ateBefore: ate,
                  stressed: stress,
                  unusualFatigue: fatigue,
                  pain: pain,
                  techniqueChanged: technique,
                ),
              ),
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Update report',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Skip'),
            ),
          ),
        ],
      ),
    );
  }

  /// A yes/no question as one full-width card with two equal halves. Tapping
  /// the chosen half again takes the answer back.
  Widget _answerCard(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool? value,
    required void Function(bool?) assign,
  }) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final item in <(String, bool)>[('Yes', true), ('No', false)])
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: item.$2 ? 0 : _gap),
                    child: _OptionTile(
                      label: item.$1,
                      selected: value == item.$2,
                      onTap: () => setState(
                        () => assign(value == item.$2 ? null : item.$2),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One selectable tile, the same height everywhere in the sheet.
class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = selected ? colors.onPrimaryContainer : colors.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selected
            ? colors.primaryContainer
            : colors.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected
                    ? colors.primary
                    : colors.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: foreground),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: foreground,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

IconData _reasonIcon(ReportReason r) => switch (r) {
  ReportReason.time => Icons.schedule_rounded,
  ReportReason.fatigue => Icons.battery_alert_rounded,
  ReportReason.pain => Icons.healing_rounded,
  ReportReason.equipment => Icons.fitness_center_rounded,
  ReportReason.preference => Icons.thumb_up_alt_outlined,
};

String _reasonText(ReportReason r) => switch (r) {
  ReportReason.time => 'Time',
  ReportReason.fatigue => 'Fatigue',
  ReportReason.pain => 'Pain',
  ReportReason.equipment => 'Equipment',
  ReportReason.preference => 'Preference',
};
