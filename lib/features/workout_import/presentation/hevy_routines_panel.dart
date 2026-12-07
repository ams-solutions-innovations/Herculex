import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_import/application/workout_import_providers.dart';
import 'package:herculex/features/workout_import/domain/hevy_routine.dart';
import 'package:intl/intl.dart';

/// Under the Hevy import: turn imported workouts into templates, picked by
/// the user. Takes no space until something has been imported from Hevy.
class HevyRoutinesPanel extends ConsumerStatefulWidget {
  const HevyRoutinesPanel({super.key});

  @override
  ConsumerState<HevyRoutinesPanel> createState() => _HevyRoutinesPanelState();
}

class _HevyRoutinesPanelState extends ConsumerState<HevyRoutinesPanel> {
  /// Session ids of the ticked routines. Nothing is ticked to begin with:
  /// a history holds many titles that were never meant as routines.
  Set<int> _ticked = const {};
  bool _saving = false;

  Future<void> _create(List<HevyRoutine> chosen) async {
    final notices = AppNotice.of(context);
    setState(() => _saving = true);
    try {
      await ref.read(hevyRoutinesRepositoryProvider).saveAsTemplates(chosen);
      notices.show('Added ${_count(chosen.length)} to your workouts.');
    } on Exception catch (e) {
      notices.show(
        'Could not create the templates. ($e)',
        kind: AppNoticeKind.error,
      );
    }
    if (mounted) {
      setState(() {
        _saving = false;
        _ticked = const {};
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final routines = ref.watch(hevyRoutinesProvider).valueOrNull;
    if (routines == null ||
        (routines.offered.isEmpty && routines.alreadyTemplates == 0)) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final chosen = [
      for (final r in routines.offered)
        if (_ticked.contains(r.sessionId)) r,
    ];
    return Padding(
      padding: const EdgeInsets.only(top: HxSpace.x4),
      child: HxCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Routines', style: theme.textTheme.titleMedium),
            const SizedBox(height: HxSpace.x1),
            const Text(
              'Make templates from the workouts you imported. Each takes the '
              'exercises, sets, reps and weights of the last time you did it.',
            ),
            const SizedBox(height: HxSpace.x2),
            // The card paints its own background, which would hide a tile's
            // ink.
            Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  for (final routine in routines.offered)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _ticked.contains(routine.sessionId),
                      onChanged: (_) => setState(
                        () => _ticked = _ticked.contains(routine.sessionId)
                            ? _ticked.difference({routine.sessionId})
                            : _ticked.union({routine.sessionId}),
                      ),
                      title: Text(routine.title),
                      subtitle: Text(_summary(routine)),
                    ),
                ],
              ),
            ),
            if (routines.alreadyTemplates > 0)
              Text('${routines.alreadyTemplates} already saved as templates.'),
            if (routines.offered.isNotEmpty) ...[
              const SizedBox(height: HxSpace.x4),
              FilledButton(
                onPressed: chosen.isEmpty || _saving
                    ? null
                    : () => _create(chosen),
                child: Text(
                  chosen.isEmpty
                      ? 'Create templates'
                      : 'Create ${_count(chosen.length)}',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// "2× · last Mon, Nov 9 · 5 exercises".
String _summary(HevyRoutine routine) => [
  '${routine.times}×',
  'last ${DateFormat.MMMEd().format(routine.lastDone)}',
  routine.exercises == 1 ? '1 exercise' : '${routine.exercises} exercises',
].join(' · ');

String _count(int templates) =>
    templates == 1 ? '1 template' : '$templates templates';
