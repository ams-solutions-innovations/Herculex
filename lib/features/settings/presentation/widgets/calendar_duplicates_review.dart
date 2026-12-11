import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/features/workouts/application/calendar_providers.dart';
import 'package:herculex/features/workouts/domain/calendar_service.dart';
import 'package:intl/intl.dart';

/// Finds workouts that have more than one event in the connected calendar
/// and lets the user remove the extras. At least one event per workout
/// always stays — the service re-checks before it deletes anything.
Future<void> reviewCalendarDuplicates(
  BuildContext context,
  WidgetRef ref,
) async {
  final service = ref.read(calendarServiceProvider);
  final calendarId = ref.read(selectedCalendarIdProvider);
  try {
    final groups = await service.findDuplicates(calendarId: calendarId);
    if (!context.mounted) return;
    if (groups.isEmpty) {
      AppNotice.show(context, 'No duplicate workouts in your calendar.');
      return;
    }
    final selected = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _DuplicatesDialog(groups: groups),
    );
    if (selected == null || selected.isEmpty) return;
    final count = await service.deleteSelectedDuplicates(
      groups,
      selected,
      calendarId: calendarId,
    );
    if (context.mounted) {
      AppNotice.show(
        context,
        count == 1 ? '1 duplicate removed.' : '$count duplicates removed.',
      );
    }
  } catch (e) {
    if (context.mounted) {
      AppNotice.show(
        context,
        'Could not check for duplicates: $e',
        kind: AppNoticeKind.error,
      );
    }
  }
}

class _DuplicatesDialog extends StatefulWidget {
  const _DuplicatesDialog({required this.groups});

  final List<CalendarDuplicateGroup> groups;

  @override
  State<_DuplicatesDialog> createState() => _DuplicatesDialogState();
}

class _DuplicatesDialogState extends State<_DuplicatesDialog> {
  final _selected = <String>{};
  static final _day = DateFormat('EEE d MMM');

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Duplicate workouts'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Pick the extra events to remove. One event per workout '
                'always stays.',
              ),
              for (final group in widget.groups) ...[
                const Divider(),
                for (final event in group.events)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(event.title ?? 'Workout'),
                    subtitle: Text(
                      event.start == null
                          ? group.marker
                          : '${_day.format(event.start!.toLocal())}, '
                                '${formatClockTime(context, event.start!.toLocal())}',
                    ),
                    value: _selected.contains(event.id),
                    onChanged: (value) => setState(() {
                      if (value == true) {
                        _selected.add(event.id);
                      } else {
                        _selected.remove(event.id);
                      }
                    }),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _selected.isEmpty
              ? null
              : () => Navigator.pop(context, _selected),
          child: const Text('Remove selected'),
        ),
      ],
    );
  }
}
