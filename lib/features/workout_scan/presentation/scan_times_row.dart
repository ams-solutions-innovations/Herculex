import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_import/application/health_import_providers.dart';
import 'package:herculex/features/workout_scan/application/workout_scan_controller.dart';
import 'package:herculex/features/workout_scan/domain/scan_window.dart';
import 'package:intl/intl.dart';

/// When a pasted workout happened. A health store's times are shown as they
/// are. Text carries only a start, so the estimated length is on screen and
/// both can be changed before anything is saved.
class ScanTimesRow extends ConsumerWidget {
  const ScanTimesRow({super.key, required this.review, required this.window});

  final ScanReview review;
  final ScanWindow window;

  static final _day = DateFormat('d MMM, HH:mm');
  static final _clock = DateFormat('HH:mm');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final start = window.startedAt;
    final end = window.endedAt;
    final sameDay = DateUtils.isSameDay(start, end);
    final ends = sameDay ? _clock.format(end) : _day.format(end);
    if (review.hasKnownTimes) {
      return Text(
        'From ${ref.watch(healthImportSourceProvider).label}: '
        '${_day.format(start)} – $ends',
        style: theme.textTheme.bodyMedium,
      );
    }
    final length = _length(end.difference(start));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: HxSpace.x2,
          children: [
            TextButton.icon(
              key: const ValueKey('scan-start'),
              onPressed: review.busy
                  ? null
                  : () => _pickStart(context, ref, start),
              icon: const Icon(Icons.schedule, size: 18),
              label: Text('Started ${_day.format(start)}'),
            ),
            TextButton.icon(
              key: const ValueKey('scan-length'),
              onPressed: review.busy
                  ? null
                  : () => _pickLength(context, ref, end.difference(start)),
              icon: const Icon(Icons.timelapse, size: 18),
              label: Text(review.lengthEstimated ? 'About $length' : length),
            ),
          ],
        ),
        Text('Ends $ends', style: theme.textTheme.bodySmall),
      ],
    );
  }

  static String _length(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    if (hours == 0) return '$minutes min';
    return minutes == 0 ? '$hours h' : '$hours h $minutes min';
  }

  Future<void> _pickStart(
    BuildContext context,
    WidgetRef ref,
    DateTime start,
  ) async {
    final controller = ref.read(workoutScanControllerProvider.notifier);
    final now = ref.read(clockProvider).now();
    final day = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
    );
    if (day == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(start),
    );
    if (time == null) return;
    controller.setTimes(
      start: DateTime(day.year, day.month, day.day, time.hour, time.minute),
    );
  }

  Future<void> _pickLength(
    BuildContext context,
    WidgetRef ref,
    Duration current,
  ) async {
    final controller = ref.read(workoutScanControllerProvider.notifier);
    var text = '${current.inMinutes}';
    final entered = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('How long did it take?'),
        content: TextFormField(
          key: const ValueKey('scan-minutes'),
          initialValue: text,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(suffixText: 'min'),
          onChanged: (value) => text = value,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('scan-minutes-done'),
            onPressed: () => Navigator.pop(context, text),
            child: const Text('Done'),
          ),
        ],
      ),
    );
    final minutes = int.tryParse(entered?.trim() ?? '');
    if (minutes == null || minutes < 1 || minutes > 24 * 60) return;
    controller.setTimes(length: Duration(minutes: minutes));
  }
}
