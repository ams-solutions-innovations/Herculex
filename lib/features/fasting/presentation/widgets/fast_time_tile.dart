import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:intl/intl.dart';

/// Both pickers must confirm before a time is changed.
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
        : () => _pick(context, ref.read(clockProvider).now()),
  );

  Future<void> _pick(BuildContext context, DateTime now) async {
    final day = await showDatePicker(
      context: context,
      currentDate: now,
      initialDate: time.isAfter(now) ? now : time,
      firstDate: DateTime(1),
      lastDate: now,
    );
    if (!context.mounted || day == null) return;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(time),
    );
    if (!context.mounted || picked == null) return;
    onPicked?.call(
      DateTime(day.year, day.month, day.day, picked.hour, picked.minute),
    );
  }
}
