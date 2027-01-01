import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/components/app_bottom_sheet.dart';
import 'package:herculex/design_system/components/hx_picker.dart';
import 'package:herculex/design_system/components/hx_settings.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/programs/domain/workout_recurrence.dart';
import 'package:intl/intl.dart';

typedef WorkoutScheduleSelection = ({
  DateTime date,
  int? minutes,
  WorkoutRecurrence? repeat,
});

enum _Repeat {
  once('Does not repeat'),
  daily('Every day'),
  weekly('Every week'),
  monthly('Every month'),
  yearly('Every year'),
  custom('Custom…');

  const _Repeat(this.label);
  final String label;

  WorkoutRepeatUnit? get unit => switch (this) {
    daily => WorkoutRepeatUnit.day,
    weekly => WorkoutRepeatUnit.week,
    monthly => WorkoutRepeatUnit.month,
    yearly => WorkoutRepeatUnit.year,
    _ => null,
  };
}

enum _End {
  never("Doesn't end"),
  date('On a date'),
  count('After a number of workouts');

  const _End(this.label);
  final String label;
}

class WorkoutScheduleSheet extends StatefulWidget {
  const WorkoutScheduleSheet({
    super.key,
    required this.templateName,
    required this.date,
  });

  final String templateName;
  final DateTime date;

  static Future<WorkoutScheduleSelection?> show(
    BuildContext context, {
    required String templateName,
    required DateTime date,
  }) => AppBottomSheet.show<WorkoutScheduleSelection>(
    context,
    builder: (_) =>
        WorkoutScheduleSheet(templateName: templateName, date: date),
  );

  @override
  State<WorkoutScheduleSheet> createState() => _WorkoutScheduleSheetState();
}

class _WorkoutScheduleSheetState extends State<WorkoutScheduleSheet> {
  late DateTime _date = widget.date.dateOnly;
  int? _minutes;
  _Repeat _repeat = _Repeat.once;
  WorkoutRepeatUnit _unit = WorkoutRepeatUnit.week;
  int _interval = 1;
  late Set<int> _weekdays = {_date.weekday};
  _End _end = _End.never;
  DateTime? _until;
  int _count = 4;

  WorkoutRecurrence? get _rule => _repeat == _Repeat.once
      ? null
      : WorkoutRecurrence(
          unit: _repeat.unit ?? _unit,
          interval: _repeat == _Repeat.custom ? _interval : 1,
          weekdays: _repeat == _Repeat.custom && _unit == WorkoutRepeatUnit.week
              ? _weekdays
              : const {},
          until: _end == _End.date ? _until : null,
          count: _end == _End.count ? _count : null,
        );

  Future<void> _pickDate({required bool ending}) async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: ending ? _until ?? _date : _date,
      firstDate: ending ? _date : DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
      helpText: ending ? 'Last day of the series' : 'Workout date',
    );
    if (chosen == null || !mounted) return;
    setState(() {
      if (ending) {
        _until = chosen;
        _end = _End.date;
        return;
      }
      if (_weekdays.length == 1 && _weekdays.contains(_date.weekday)) {
        _weekdays = {chosen.weekday};
      }
      _date = chosen;
      if (_until?.isBefore(chosen) == true) _until = chosen;
    });
  }

  Future<void> _pickTime() async {
    final minutes = _minutes ?? 18 * 60;
    final chosen = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (chosen == null || !mounted) return;
    setState(() => _minutes = chosen.hour * 60 + chosen.minute);
  }

  Future<void> _pickRepeat() async {
    final chosen = await showHxPicker<_Repeat>(
      context,
      title: 'Repeat',
      selected: _repeat,
      options: [
        for (final value in _Repeat.values)
          HxPickerOption(value: value, label: value.label),
      ],
    );
    if (chosen == null || !mounted) return;
    setState(() => _repeat = chosen);
  }

  Future<void> _pickUnit() async {
    final chosen = await showHxPicker<WorkoutRepeatUnit>(
      context,
      title: 'Repeat unit',
      selected: _unit,
      options: [
        for (final value in WorkoutRepeatUnit.values)
          HxPickerOption(value: value, label: value.name),
      ],
    );
    if (chosen == null || !mounted) return;
    setState(() => _unit = chosen);
  }

  Future<void> _pickEnd() async {
    final chosen = await showHxPicker<_End>(
      context,
      title: 'Ends',
      selected: _end,
      options: [
        for (final value in _End.values)
          HxPickerOption(value: value, label: value.label),
      ],
    );
    if (chosen == null || !mounted) return;
    switch (chosen) {
      case _End.date:
        await _pickDate(ending: true);
      case _End.count:
        final count = await _number('Number of workouts', _count);
        if (count == null || !mounted) return;
        setState(() {
          _count = count;
          _end = _End.count;
        });
      case _End.never:
        setState(() => _end = _End.never);
    }
  }

  Future<int?> _number(String title, int value) {
    var amount = value;
    return showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(title),
          content: TextFormField(
            initialValue: '$value',
            autofocus: true,
            keyboardType: TextInputType.number,
            onChanged: (text) => update(() => amount = int.tryParse(text) ?? 0),
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: amount < 1
                  ? null
                  : () => Navigator.pop(context, amount),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }

  HxSettingsTile _field(
    IconData icon,
    String label,
    String value,
    VoidCallback onTap,
  ) => HxSettingsTile(
    icon: icon,
    label: label,
    subtitle: value,
    onTap: onTap,
    trailing: Icon(Icons.chevron_right, color: context.hx.onSurfaceVariant),
  );

  @override
  Widget build(BuildContext context) {
    final repeat = _rule;
    final hasDate = repeat == null || repeat.dates(_date).firstOrNull != null;
    return AppBottomSheet(
      title: 'Schedule workout',
      subtitle: widget.templateName,
      initialSize: 0.79,
      trailing: FilledButton(
        onPressed: hasDate
            ? () => Navigator.pop(context, (
                date: _date,
                minutes: _minutes,
                repeat: repeat,
              ))
            : null,
        child: const Text('Save'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HxSettingsCard(
            children: [
              _field(
                Icons.calendar_today_outlined,
                'Date',
                DateFormat.yMMMEd().format(_date),
                () => _pickDate(ending: false),
              ),
              const HxSettingsDivider(),
              HxSettingsTile(
                icon: Icons.schedule_outlined,
                label: 'Start time',
                onTap: _pickTime,
                subtitle: _minutes == null
                    ? 'No set time'
                    : formatMinuteOfDay(context, _minutes!),
                trailing: _minutes == null
                    ? const Icon(Icons.chevron_right)
                    : IconButton(
                        tooltip: 'Clear time',
                        onPressed: () => setState(() => _minutes = null),
                        icon: const Icon(Icons.close),
                      ),
              ),
              const HxSettingsDivider(),
              _field(
                Icons.repeat_rounded,
                'Repeat',
                _repeat.label,
                _pickRepeat,
              ),
              if (_repeat == _Repeat.custom) ...[
                const HxSettingsDivider(),
                _field(
                  Icons.tune_rounded,
                  'Interval',
                  'Every $_interval ${_unit.name}${_interval == 1 ? '' : 's'}',
                  () async {
                    final number = await _number('Repeat every', _interval);
                    if (number == null || !mounted) return;
                    setState(() => _interval = number);
                  },
                ),
                const HxSettingsDivider(),
                _field(
                  Icons.event_repeat_rounded,
                  'Repeat unit',
                  _unit.name,
                  _pickUnit,
                ),
                if (_unit == WorkoutRepeatUnit.week)
                  Padding(
                    padding: const EdgeInsets.all(HxSpace.x4),
                    child: Wrap(
                      spacing: HxSpace.x2,
                      children: [
                        for (var i = 0; i < 7; i++)
                          FilterChip(
                            label: Text(
                              DateFormat(
                                'EEE',
                              ).format(_date.weekStart().addDays(i)),
                            ),
                            selected: _weekdays.contains(i + 1),
                            onSelected: (selected) => setState(() {
                              if (selected) {
                                _weekdays.add(i + 1);
                              } else if (_weekdays.length > 1) {
                                _weekdays.remove(i + 1);
                              }
                            }),
                          ),
                      ],
                    ),
                  ),
              ],
              if (repeat != null) ...[
                const HxSettingsDivider(),
                _field(Icons.event_busy_outlined, 'Ends', switch (_end) {
                  _End.date => DateFormat.yMMMd().format(_until!),
                  _End.count =>
                    'After $_count ${_count == 1 ? 'workout' : 'workouts'}',
                  _End.never => _End.never.label,
                }, _pickEnd),
              ],
            ],
          ),
          if (!hasDate)
            Padding(
              padding: const EdgeInsets.only(top: HxSpace.x3),
              child: Text(
                'Choose an end date that includes at least one workout.',
                style: TextStyle(color: context.hx.danger),
              ),
            ),
        ],
      ),
    );
  }
}
