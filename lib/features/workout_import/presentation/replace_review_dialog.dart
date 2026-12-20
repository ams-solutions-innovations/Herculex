import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_import/domain/replace_review.dart';
import 'package:intl/intl.dart';

/// Asks, one pair at a time, what to do with each Apple Health summary a
/// Hevy import describes in full. Returns the choices keyed by the summary's
/// session id, or null when the user closes the review: then nothing is
/// imported or deleted.
Future<Map<int, ReplaceChoice>?> showReplaceReview(
  BuildContext context,
  List<ReplacePair> pairs,
) => showDialog<Map<int, ReplaceChoice>>(
  context: context,
  barrierDismissible: false,
  useSafeArea: false,
  builder: (_) => ReplaceReviewDialog(pairs: pairs),
);

/// A page per pair: the health entry above, the workout that replaces it
/// below, and Replace / Keep both / Skip. Swipe sideways between pairs.
class ReplaceReviewDialog extends StatefulWidget {
  final List<ReplacePair> pairs;

  const ReplaceReviewDialog({super.key, required this.pairs});

  @override
  State<ReplaceReviewDialog> createState() => _ReplaceReviewDialogState();
}

class _ReplaceReviewDialogState extends State<ReplaceReviewDialog> {
  final _controller = PageController();
  late final Map<int, ReplaceChoice> _choices = {
    for (final pair in widget.pairs)
      pair.summary.sessionId: ReplaceChoice.replace,
  };
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _isLast => _page == widget.pairs.length - 1;

  void _choose(ReplacePair pair, ReplaceChoice choice) {
    setState(() => _choices[pair.summary.sessionId] = choice);
    if (_isLast) return;
    // The slide is a courtesy; with Reduce Motion the page just changes.
    if (MediaQuery.of(context).disableAnimations) {
      _controller.jumpToPage(_page + 1);
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    }
  }

  String get _tally {
    final parts = [
      for (final choice in ReplaceChoice.values)
        if (_choices.values.where((c) => c == choice).length case final n
            when n > 0)
          '$n ${choice.label.toLowerCase()}',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = widget.pairs.length;
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text('${_page + 1} of $count'),
          centerTitle: true,
        ),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  HxSpace.x4,
                  HxSpace.x1,
                  HxSpace.x4,
                  HxSpace.x2,
                ),
                child: Text(
                  'Hevy has the full sets for ${count == 1 ? 'a workout' : 'workouts'} '
                  'Apple Health only recorded in summary. '
                  'Nothing changes until you finish.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: count,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (context, i) => _PairPage(
                    pair: widget.pairs[i],
                    choice: _choices[widget.pairs[i].summary.sessionId]!,
                    onChoose: (c) => _choose(widget.pairs[i], c),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(HxSpace.x4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _tally,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: HxSpace.x3),
                    FilledButton(
                      onPressed: () => Navigator.pop(
                        context,
                        Map<int, ReplaceChoice>.unmodifiable(_choices),
                      ),
                      child: const Text('Finish review'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PairPage extends StatelessWidget {
  final ReplacePair pair;
  final ReplaceChoice choice;
  final ValueChanged<ReplaceChoice> onChoose;

  const _PairPage({
    required this.pair,
    required this.choice,
    required this.onChoose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final summary = pair.summary;
    final workout = pair.replacement;
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: HxSpace.x4),
      children: [
        Text(
          'In Apple Health',
          style: theme.textTheme.labelLarge?.copyWith(
            color: hx.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: HxSpace.x2),
        HxCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(summary.title, style: theme.textTheme.titleMedium),
              const SizedBox(height: HxSpace.x1),
              Text(
                _when(summary.startedAt, summary.endedAt, summary.caloriesKcal),
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
        const SizedBox(height: HxSpace.x3),
        Center(
          child: Icon(Icons.arrow_downward_rounded, color: hx.onSurfaceVariant),
        ),
        const SizedBox(height: HxSpace.x3),
        Text(
          'Replaced by the Hevy workout',
          style: theme.textTheme.labelLarge?.copyWith(
            color: hx.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: HxSpace.x2),
        HxCard(
          accent: hx.primary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(workout.title, style: theme.textTheme.titleMedium),
              const SizedBox(height: HxSpace.x1),
              Text(
                _when(workout.startedAt, workout.endedAt, workout.caloriesKcal),
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: HxSpace.x2),
              Text(
                '${_plural(workout.exercises.length, 'exercise')} · '
                '${_plural(workout.setCount, 'set')}',
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: HxSpace.x1),
              for (final exercise in workout.exercises.take(_listedExercises))
                Text(
                  '${exercise.title} · '
                  '${_plural(exercise.sets.length, 'set')}',
                  style: theme.textTheme.bodyMedium,
                ),
              if (workout.exercises.length > _listedExercises)
                Text(
                  '+${workout.exercises.length - _listedExercises} more',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: hx.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: HxSpace.x6),
        SegmentedButton<ReplaceChoice>(
          showSelectedIcon: false,
          segments: [
            for (final c in ReplaceChoice.values)
              ButtonSegment(value: c, label: Text(c.label)),
          ],
          selected: {choice},
          onSelectionChanged: (s) => onChoose(s.single),
        ),
        const SizedBox(height: HxSpace.x2),
        Text(
          switch (choice) {
            ReplaceChoice.replace =>
              'The summary is deleted and the full workout takes its place.',
            ReplaceChoice.keepBoth =>
              'The full workout is added and the summary stays.',
            ReplaceChoice.skip =>
              'This workout is not imported and the summary stays.',
          },
          style: theme.textTheme.bodySmall?.copyWith(
            color: hx.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: HxSpace.x4),
      ],
    );
  }

  static const _listedExercises = 6;

  static String _plural(int n, String noun) =>
      n == 1 ? '1 $noun' : '$n ${noun}s';

  static String _when(DateTime start, DateTime end, int? kcal) {
    final day = DateFormat.MMMEd().format(start);
    final time = DateFormat.Hm();
    final minutes = end.difference(start).inMinutes;
    return [
      '$day, ${time.format(start)}–${time.format(end)}',
      '$minutes min',
      if (kcal != null) '$kcal kcal',
    ].join(' · ');
  }
}
