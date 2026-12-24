import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:intl/intl.dart';

/// Asks for a date, then a time. Null when either picker is closed, so both
/// must be confirmed before anything changes. Today with a time still to come
/// can be picked: whoever saves the value refuses it.
Future<DateTime?> pickPastDateTime(
  BuildContext context, {
  required DateTime initial,
  required DateTime now,
}) async {
  final day = await showDatePicker(
    context: context,
    currentDate: now,
    initialDate: initial.isAfter(now) ? now : initial,
    firstDate: DateTime(1),
    lastDate: now,
  );
  if (!context.mounted || day == null) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
  );
  if (time == null) return null;
  return DateTime(day.year, day.month, day.day, time.hour, time.minute);
}

/// A date and time shown in one row, both editable.
class FastTimeTile extends ConsumerWidget {
  const FastTimeTile({
    super.key,
    required this.label,
    required this.icon,
    required this.time,
    required this.onPicked,
  });

  final String label;
  final IconData icon;
  final DateTime time;
  final ValueChanged<DateTime>? onPicked;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(label),
    subtitle: Text(
      '${DateFormat('d MMM yyyy').format(time)} · ${formatClockTime(context, time)}',
    ),
    trailing: const Icon(Icons.edit_outlined, size: 18),
    onTap: onPicked == null
        ? null
        : () async {
            final picked = await pickPastDateTime(
              context,
              initial: time,
              now: ref.read(clockProvider).now(),
            );
            if (picked != null && context.mounted) onPicked?.call(picked);
          },
  );
}
