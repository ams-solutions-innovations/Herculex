import 'package:flutter/material.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/nutrition/domain/meal_time.dart';

/// What the sheet gives back: the time picked, or null to clear it.
typedef EatenAtChoice = ({DateTime? eatenAt});

/// Asks roughly when a meal was eaten. "Approximately" is enough, since the
/// sleep and fasting readings work in hours. For today it offers quick choices
/// (Just now, 30 min ago, ...); on any date, "Pick time…" opens a time picker
/// whose answer goes through [eatenAtFor], so a time after midnight lands on
/// the next calendar day.
class EatenAtPickerSheet extends StatelessWidget {
  const EatenAtPickerSheet._({
    required this.diaryDate,
    required this.now,
    required this.current,
  });

  final DateTime diaryDate;
  final DateTime now;
  final DateTime? current;

  /// null = cancelled; `(eatenAt: null)` = "Clear time".
  static Future<EatenAtChoice?> show(
    BuildContext context, {
    required DateTime diaryDate,
    required DateTime now,
    DateTime? current,
  }) => showModalBottomSheet<EatenAtChoice>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) =>
        EatenAtPickerSheet._(diaryDate: diaryDate, now: now, current: current),
  );

  static const _quickChoices = <(String, Duration)>[
    ('Just now', Duration.zero),
    ('30 min ago', Duration(minutes: 30)),
    ('1 h ago', Duration(hours: 1)),
    ('2 h ago', Duration(hours: 2)),
    ('3 h ago', Duration(hours: 3)),
  ];

  bool get _isToday => diaryDate.dateOnly == now.dateOnly;

  Future<void> _pickTime(BuildContext context) async {
    final initial =
        current ?? (_isToday ? now : diaryDate.add(const Duration(hours: 12)));
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (picked == null || !context.mounted) return;
    Navigator.of(context).pop((
      eatenAt: eatenAtFor(
        diaryDate: diaryDate,
        hour: picked.hour,
        minute: picked.minute,
        now: now,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'When did you eat this?',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (_isToday)
              for (final (label, ago) in _quickChoices)
                ListTile(
                  title: Text(label),
                  onTap: () =>
                      Navigator.of(context).pop((eatenAt: now.subtract(ago))),
                ),
            ListTile(
              leading: const Icon(Icons.schedule_rounded),
              title: const Text('Pick time…'),
              onTap: () => _pickTime(context),
            ),
            if (current != null)
              ListTile(
                leading: const Icon(Icons.clear_rounded),
                title: const Text('Clear time'),
                onTap: () => Navigator.of(context).pop((eatenAt: null)),
              ),
          ],
        ),
      ),
    );
  }
}
