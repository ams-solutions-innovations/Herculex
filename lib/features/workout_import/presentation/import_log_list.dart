import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/features/workout_import/domain/import_log_entry.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:intl/intl.dart';

/// The import logbook: one row per import with its app, date and size, and
/// an Undo until it has been undone.
class ImportLogList extends StatelessWidget {
  final List<ImportLogEntry> entries;
  final ValueChanged<ImportLogEntry> onUndo;

  const ImportLogList({super.key, required this.entries, required this.onUndo});

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Text(
        'No imports yet.',
        style: Theme.of(context).textTheme.bodyMedium,
      );
    }
    final date = DateFormat.yMMMd().add_Hm();
    return HxSettingsCard(
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const HxSettingsDivider(),
          HxSettingsTile(
            icon: entries[i].isUndone
                ? Icons.history_toggle_off_rounded
                : Icons.history_rounded,
            label:
                '${entries[i].source.label} · '
                '${date.format(entries[i].importedAt)}',
            subtitle: _summary(entries[i], date),
            trailing: entries[i].isUndone
                ? null
                : TextButton(
                    onPressed: () => onUndo(entries[i]),
                    child: const Text('Undo'),
                  ),
          ),
        ],
      ],
    );
  }

  static String _summary(ImportLogEntry entry, DateFormat date) {
    final parts = [
      '${entry.workouts} workouts',
      if (!entry.source.isHealth) '${entry.sets} sets',
      if (entry.skipped > 0) '${entry.skipped} skipped',
      if (entry.undoneAt case final undone?) 'undone ${date.format(undone)}',
    ];
    return parts.join(' · ');
  }
}
