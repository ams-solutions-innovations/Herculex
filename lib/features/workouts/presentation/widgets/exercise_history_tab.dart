import 'package:flutter/material.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/domain/exercise_progress.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_detail_chrome.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_history_session_card.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_progress_format.dart';
import 'package:intl/intl.dart' show DateFormat;

enum _Filter { all, records, workout }

/// Every session, grouped by month, one of them open at a time.
class ExerciseHistoryTab extends StatefulWidget {
  const ExerciseHistoryTab({
    super.key,
    required this.progress,
    required this.format,
    required this.onOpenWorkout,
    this.showVariant = false,
  });

  final ExerciseProgress progress;
  final ExerciseProgressFormat format;
  final ValueChanged<int> onOpenWorkout;
  final bool showVariant;

  /// How many sessions each "Show older sessions" adds.
  static const pageSize = 10;

  @override
  State<ExerciseHistoryTab> createState() => _ExerciseHistoryTabState();
}

class _ExerciseHistoryTabState extends State<ExerciseHistoryTab> {
  _Filter _filter = _Filter.all;
  int _shown = ExerciseHistoryTab.pageSize;
  late int? _openSessionId = widget.progress.sessions.firstOrNull?.sessionId;

  @override
  Widget build(BuildContext context) {
    final progress = widget.progress;
    final frequent = progress.mostFrequentWorkoutName;
    final filtered = [
      for (final session in progress.sessions)
        if (switch (_filter) {
          _Filter.all => true,
          _Filter.records => session.isRecord,
          _Filter.workout => session.workoutName == frequent,
        })
          session,
    ];
    final months = <(int, int), List<ExerciseSessionEntry>>{};
    for (final session in filtered.take(_shown)) {
      months
          .putIfAbsent((session.date.year, session.date.month), () => [])
          .add(session);
    }
    // The header counts the whole month, not just the sessions paged in.
    int monthTotal((int, int) month) =>
        filtered.where((s) => (s.date.year, s.date.month) == month).length;

    final hx = context.hx;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StatTiles(progress: progress, format: widget.format),
        const SizedBox(height: 16),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _filterChip(_Filter.all, 'All'),
            _filterChip(_Filter.records, 'PRs only'),
            if (frequent != null) _filterChip(_Filter.workout, frequent),
          ],
        ),
        if (filtered.isEmpty) ...[
          const SizedBox(height: 24),
          Text(
            'No sessions match this filter.',
            textAlign: TextAlign.center,
            style: exerciseTextStyle(context, 14, color: hx.secondary),
          ),
        ],
        for (final month in months.entries) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    DateFormat('MMMM yyyy').format(month.value.first.date),
                    style: exerciseTextStyle(
                      context,
                      15,
                      weight: FontWeight.w800,
                      color: hx.onSurfaceVariant,
                    ),
                  ),
                ),
                Text(
                  '${monthTotal(month.key)} '
                  '${monthTotal(month.key) == 1 ? 'session' : 'sessions'}',
                  style: exerciseTextStyle(context, 12, color: hx.secondary),
                ),
              ],
            ),
          ),
          for (final session in month.value) ...[
            const SizedBox(height: 8),
            ExerciseHistorySessionCard(
              key: ValueKey(session.sessionId),
              entry: session,
              format: widget.format,
              expanded: session.sessionId == _openSessionId,
              showVariant: widget.showVariant,
              onToggle: () => setState(() {
                _openSessionId = session.sessionId == _openSessionId
                    ? null
                    : session.sessionId;
              }),
              onOpenWorkout: () => widget.onOpenWorkout(session.sessionId),
            ),
          ],
        ],
        if (filtered.length > _shown) ...[
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () =>
                setState(() => _shown += ExerciseHistoryTab.pageSize),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              side: BorderSide(color: hx.outlineVariant),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Text(
              'Show older sessions',
              style: exerciseTextStyle(
                context,
                14,
                weight: FontWeight.w800,
                color: hx.primaryText,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _filterChip(_Filter filter, String label) {
    final hx = context.hx;
    final selected = _filter == filter;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (selected) return;
          Haptics.selection();
          setState(() {
            _filter = filter;
            _shown = ExerciseHistoryTab.pageSize;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? hx.primaryContainer
                : hx.primaryContainer.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(19),
            border: Border.all(
              color: selected ? hx.primaryText : hx.outlineVariant,
            ),
          ),
          child: Text(
            label,
            style: exerciseTextStyle(
              context,
              13,
              weight: FontWeight.w800,
              color: selected ? hx.onSurface : hx.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _StatTiles extends StatelessWidget {
  const _StatTiles({required this.progress, required this.format});

  final ExerciseProgress progress;
  final ExerciseProgressFormat format;

  @override
  Widget build(BuildContext context) {
    final total = format.grandTotal(progress.grandTotal);
    return Row(
      children: [
        Expanded(
          child: _tile(
            context,
            '${progress.sessions.length}',
            null,
            'sessions',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _tile(
            context,
            '${progress.workingSets}',
            null,
            'working sets',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _tile(
            context,
            total.value,
            total.unit,
            progress.isLoadScored ? 'total lifted' : 'in total',
          ),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, String value, String? unit, String label) {
    final hx = context.hx;
    return ExercisePanel(
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                text: value,
                style: exerciseDisplayStyle(context, 22),
                children: [
                  if (unit != null && unit.isNotEmpty)
                    TextSpan(
                      text: ' $unit',
                      style: exerciseDisplayStyle(
                        context,
                        13,
                        color: hx.secondary,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Text(
            label,
            style: exerciseTextStyle(context, 12, color: hx.secondary),
          ),
        ],
      ),
    );
  }
}
