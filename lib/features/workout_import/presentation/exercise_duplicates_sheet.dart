import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/app_bottom_sheet.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_import/application/exercise_duplicates_providers.dart';
import 'package:herculex/features/workout_import/data/exercise_duplicates_repository.dart';
import 'package:herculex/features/workouts/application/merged_exercises_provider.dart';
import 'package:herculex/features/workouts/application/own_one_rep_max_provider.dart';
import 'package:herculex/features/workouts/data/merged_exercises.dart';

/// What sets apart two exercises people call by one name.
const _howItIsDone = <String, String>{
  'kettlebell-push-press': 'Small knee dip, then press overhead',
  'push-press': 'Small knee dip, then press overhead',
  'kettlebell-thruster': 'Full squat, then press overhead',
  'thruster': 'Full squat, then press overhead',
};

/// Opens the sheet, and only shows when there is something to combine or undo.
class ExerciseDuplicatesRow extends ConsumerWidget {
  const ExerciseDuplicatesRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final found = ref.watch(exerciseDuplicatesProvider).asData?.value;
    if (found == null) return const SizedBox.shrink();
    final merged = ref.watch(mergedExercisesProvider).merged.length;
    if (found.isEmpty && merged == 0) return const SizedBox.shrink();
    final hx = context.hx;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: HxSpace.x3),
      child: HxCard(
        padding: const EdgeInsets.all(HxSpace.x4),
        onTap: () => ExerciseDuplicatesSheet.show(context),
        child: Row(
          children: [
            Icon(Icons.call_merge_rounded, color: hx.domainTraining),
            const SizedBox(width: HxSpace.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    found.isEmpty
                        ? 'Combined exercises'
                        : 'Same exercise twice?',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    found.isEmpty
                        ? '$merged of yours combined with the app\'s'
                        : '${found.length} of yours look like ones the app has',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: hx.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: hx.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

/// Lets the member fold their own exercises into the catalogue's, and take it
/// back.
class ExerciseDuplicatesSheet extends ConsumerStatefulWidget {
  const ExerciseDuplicatesSheet({super.key});

  static Future<void> show(BuildContext context) => AppBottomSheet.show<void>(
    context,
    builder: (_) => const ExerciseDuplicatesSheet(),
  );

  @override
  ConsumerState<ExerciseDuplicatesSheet> createState() =>
      _ExerciseDuplicatesSheetState();
}

class _ExerciseDuplicatesSheetState
    extends ConsumerState<ExerciseDuplicatesSheet> {
  /// Unticked exercises, by local id.
  final _skipped = <int>{};

  /// The member's pick where a name can mean two exercises: own id to target.
  final _picked = <int, ExerciseCatalogData>{};
  bool _busy = false;
  String? _problem;

  ExerciseCatalogData? _targetOf(ExerciseDuplicate d) {
    if (_skipped.contains(d.own.id)) return null;
    return _picked[d.own.id] ??
        (d.options.length == 1 ? d.options.first : null);
  }

  Future<void> _run(Future<void> Function() change) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    String? problem;
    try {
      await change();
    } on StateError catch (e) {
      problem = e.message;
    } on Exception {
      problem = 'That did not work. Nothing was lost, try again.';
    }
    if (!mounted) return;
    ref
      ..invalidate(mergedExercisesProvider)
      ..invalidate(ownOneRepMaxesProvider);
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  Future<void> _combine(List<ExerciseDuplicate> found) => _run(() async {
    final repository = ref.read(exerciseDuplicatesRepositoryProvider);
    for (final duplicate in found) {
      if (_targetOf(duplicate) case final target?) {
        await repository.merge(duplicate.own, target);
      }
    }
  });

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final theme = Theme.of(context);
    final async = ref.watch(exerciseDuplicatesProvider);
    final found = async.asData?.value ?? const <ExerciseDuplicate>[];
    final merged = ref.watch(mergedExercisesProvider).merged.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final ready = found.where((d) => _targetOf(d) != null).length;
    return AppBottomSheet(
      title: 'Same exercise twice?',
      subtitle:
          'These are yours, and the app already has them. Combining moves your '
          'workouts and templates to the app\'s one. You can undo it.',
      initialSize: 0.8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (async.isLoading && found.isEmpty)
            const Padding(
              padding: EdgeInsets.all(HxSpace.x6),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (async.hasError)
            const Text('Your exercises could not be read. Try again later.')
          else if (found.isEmpty)
            const Text('Nothing left to combine.'),
          for (final duplicate in found) ...[
            _DuplicateTile(
              duplicate: duplicate,
              selected: !_skipped.contains(duplicate.own.id),
              picked: _picked[duplicate.own.id],
              onSelected: (on) => setState(
                () => on
                    ? _skipped.remove(duplicate.own.id)
                    : _skipped.add(duplicate.own.id),
              ),
              onPicked: (target) => setState(() {
                _picked[duplicate.own.id] = target;
                _skipped.remove(duplicate.own.id);
              }),
              onDifferent: () => _run(
                () => ref
                    .read(exerciseDuplicatesRepositoryProvider)
                    .keepSeparate(duplicate.own),
              ),
            ),
            Divider(height: 1, color: hx.outlineVariant),
          ],
          if (_problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: HxSpace.x3),
              child: Text(
                problem,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          if (found.isNotEmpty) ...[
            const SizedBox(height: HxSpace.x4),
            FilledButton(
              onPressed: _busy || ready == 0 ? null : () => _combine(found),
              child: Text(
                _busy
                    ? 'Combining…'
                    : ready == 1
                    ? 'Combine 1 exercise'
                    : 'Combine $ready exercises',
              ),
            ),
          ],
          if (merged.isNotEmpty) ...[
            const SizedBox(height: HxSpace.x6),
            Text(
              'Combined',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final one in merged) _mergedRow(one),
          ],
        ],
      ),
    );
  }

  Widget _mergedRow(MergedExercise merged) => Row(
    children: [
      Expanded(child: Text(merged.name)),
      TextButton(
        onPressed: _busy
            ? null
            : () => _run(
                () =>
                    ref.read(exerciseDuplicatesRepositoryProvider).undo(merged),
              ),
        child: const Text('Undo'),
      ),
    ],
  );
}

class _DuplicateTile extends StatelessWidget {
  const _DuplicateTile({
    required this.duplicate,
    required this.selected,
    required this.picked,
    required this.onSelected,
    required this.onPicked,
    required this.onDifferent,
  });

  final ExerciseDuplicate duplicate;
  final bool selected;
  final ExerciseCatalogData? picked;
  final ValueChanged<bool> onSelected;
  final ValueChanged<ExerciseCatalogData> onPicked;
  final VoidCallback onDifferent;

  static String _count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
    );
    final choose = duplicate.options.length > 1;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: HxSpace.x2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!choose)
            Checkbox(
              value: selected,
              semanticLabel: 'Combine ${duplicate.own.name}',
              onChanged: (on) => onSelected(on ?? false),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: HxSpace.x3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    duplicate.own.name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (choose) ...[
                    Text('Which one do you do?', style: quiet),
                    for (final option in duplicate.options)
                      _OptionRow(
                        option: option,
                        picked: picked?.id == option.id,
                        onTap: () => onPicked(option),
                      ),
                  ] else
                    Row(
                      children: [
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 16,
                          color: hx.primary,
                        ),
                        const SizedBox(width: HxSpace.x1),
                        Expanded(child: Text(duplicate.options.first.name)),
                      ],
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_count(duplicate.workouts, 'workout')} · '
                          '${_count(duplicate.templates, 'template')}',
                          style: quiet,
                        ),
                      ),
                      TextButton(
                        onPressed: onDifferent,
                        child: const Text('Not the same'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.option,
    required this.picked,
    required this.onTap,
  });

  final ExerciseCatalogData option;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return InkWell(
      onTap: onTap,
      borderRadius: HxRadius.mdAll,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: HxSpace.x2),
        child: Row(
          children: [
            Icon(
              picked
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: picked ? hx.primary : hx.onSurfaceVariant,
            ),
            const SizedBox(width: HxSpace.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(option.name),
                  if (_howItIsDone[option.slug] case final how?)
                    Text(
                      how,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: hx.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
