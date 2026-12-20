import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_scan/domain/scanned_workout.dart';

/// Edit one scanned exercise: its name (which decides the match) and every
/// set's reps and weight. Returns null when the user closes it without saving.
Future<ScannedExercise?> showScanExerciseSheet(
  BuildContext context,
  ScannedExercise exercise,
) {
  return showModalBottomSheet<ScannedExercise>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ScanExerciseSheet(exercise: exercise),
  );
}

class _SetFields {
  _SetFields(ScannedSet set, WeightFormat weight)
    : reps = TextEditingController(text: set.reps?.toString() ?? ''),
      weight = TextEditingController(
        text: set.weightKg == null ? '' : weight.formatValue(set.weightKg!),
      ),
      duration = TextEditingController(
        text: set.durationSeconds?.toString() ?? '',
      );

  final TextEditingController reps;
  final TextEditingController weight;
  final TextEditingController duration;

  void dispose() {
    reps.dispose();
    weight.dispose();
    duration.dispose();
  }
}

class _ScanExerciseSheet extends ConsumerStatefulWidget {
  const _ScanExerciseSheet({required this.exercise});

  final ScannedExercise exercise;

  @override
  ConsumerState<_ScanExerciseSheet> createState() => _ScanExerciseSheetState();
}

class _ScanExerciseSheetState extends ConsumerState<_ScanExerciseSheet> {
  late final TextEditingController _name;
  late final List<_SetFields> _sets;
  late final WeightFormat _weight;

  @override
  void initState() {
    super.initState();
    _weight = ref.read(weightFormatProvider);
    _name = TextEditingController(text: widget.exercise.name);
    _sets = [for (final s in widget.exercise.sets) _SetFields(s, _weight)];
  }

  @override
  void dispose() {
    _name.dispose();
    for (final s in _sets) {
      s.dispose();
    }
    super.dispose();
  }

  static double? _number(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  ScannedExercise _result() {
    final name = _name.text.trim();
    return ScannedExercise(
      name: name.isEmpty ? widget.exercise.name : name,
      notes: widget.exercise.notes,
      sets: [
        for (final s in _sets)
          ScannedSet(
            reps: _positiveInt(s.reps.text),
            weightKg: switch (_number(s.weight.text)) {
              final w? when w >= 0 => _weight.toKg(w),
              _ => null,
            },
            durationSeconds: _positiveInt(s.duration.text),
          ),
      ],
    );
  }

  static int? _positiveInt(String text) {
    final n = _number(text);
    return n != null && n >= 1 ? n.round() : null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showDuration = widget.exercise.sets.any(
      (s) => s.durationSeconds != null,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        HxSpace.x5,
        0,
        HxSpace.x5,
        MediaQuery.viewInsetsOf(context).bottom + HxSpace.x5,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('scan-edit-name'),
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Exercise',
                helperText:
                    'Type the name the way Herculex lists it to match it.',
              ),
            ),
            const SizedBox(height: HxSpace.x4),
            Text('Sets', style: theme.textTheme.titleSmall),
            const SizedBox(height: HxSpace.x2),
            for (var i = 0; i < _sets.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: HxSpace.x2),
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: Text('${i + 1}', style: theme.textTheme.bodyLarge),
                    ),
                    Expanded(
                      child: TextField(
                        key: ValueKey('scan-edit-reps-$i'),
                        controller: _sets[i].reps,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Reps'),
                      ),
                    ),
                    const SizedBox(width: HxSpace.x2),
                    Expanded(
                      child: TextField(
                        key: ValueKey('scan-edit-weight-$i'),
                        controller: _sets[i].weight,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Weight (${_weight.suffix})',
                        ),
                      ),
                    ),
                    if (showDuration) ...[
                      const SizedBox(width: HxSpace.x2),
                      Expanded(
                        child: TextField(
                          key: ValueKey('scan-edit-seconds-$i'),
                          controller: _sets[i].duration,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Sec'),
                        ),
                      ),
                    ],
                    IconButton(
                      tooltip: 'Remove set',
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => setState(() {
                        _sets.removeAt(i).dispose();
                      }),
                    ),
                  ],
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('scan-edit-add-set'),
                icon: const Icon(Icons.add),
                label: const Text('Add set'),
                onPressed: () => setState(
                  () => _sets.add(_SetFields(const ScannedSet(), _weight)),
                ),
              ),
            ),
            const SizedBox(height: HxSpace.x3),
            FilledButton(
              key: const ValueKey('scan-edit-save'),
              onPressed: () => Navigator.pop(context, _result()),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}
