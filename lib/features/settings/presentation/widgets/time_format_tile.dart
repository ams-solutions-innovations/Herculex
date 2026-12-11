import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/features/settings/application/clock_format_provider.dart';

/// Settings → Preferences → Time format: System, 12-hour or 24-hour.
class TimeFormatTile extends ConsumerWidget {
  const TimeFormatTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final format = ref.watch(clockFormatProvider);
    return Column(
      children: [
        const HxSettingsTile(
          icon: Icons.schedule_rounded,
          label: 'Time format',
          subtitle: 'System follows your phone',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: SegmentedButton<ClockFormat>(
            showSelectedIcon: false,
            segments: [
              for (final f in ClockFormat.values)
                ButtonSegment(value: f, label: Text(f.label)),
            ],
            selected: {format},
            onSelectionChanged: (picked) =>
                ref.read(clockFormatProvider.notifier).set(picked.single),
          ),
        ),
      ],
    );
  }
}
