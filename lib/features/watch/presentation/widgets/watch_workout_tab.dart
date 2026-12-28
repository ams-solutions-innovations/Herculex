import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/features/watch/application/watch_layout_provider.dart';
import 'package:herculex/features/watch/domain/watch_layout.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';

typedef _Row = ({
  String id,
  IconData icon,
  String label,
  String subtitle,
  bool Function(WatchSwitches) read,
  WatchSwitches Function(WatchSwitches, bool) write,
});

final List<_Row> _rows = [
  (
    id: 'heart',
    icon: Icons.favorite_outline_rounded,
    label: 'Heart rate',
    subtitle: 'Next to Log set',
    read: (s) => s.heart,
    write: (s, on) => s.copyWith(heart: on),
  ),
  (
    id: 'weightColours',
    icon: Icons.palette_outlined,
    label: 'Weight colours',
    subtitle: 'Blue for easy, black for a new best',
    read: (s) => s.weightColours,
    write: (s, on) => s.copyWith(weightColours: on),
  ),
  (
    id: 'autoRest',
    icon: Icons.timer_outlined,
    label: 'Rest starts by itself',
    subtitle: 'After every set',
    read: (s) => s.autoRest,
    write: (s, on) => s.copyWith(autoRest: on),
  ),
  (
    id: 'askKeep',
    icon: Icons.playlist_add_check_rounded,
    label: 'Ask to keep changes',
    subtitle: 'New exercises and extra sets',
    read: (s) => s.askKeep,
    write: (s, on) => s.copyWith(askKeep: on),
  ),
  (
    id: 'rpe',
    icon: Icons.speed_rounded,
    label: 'RPE',
    subtitle: 'How hard the set was',
    read: (s) => s.rpe,
    write: (s, on) => s.copyWith(rpe: on),
  ),
];

/// What the watch shows and asks while training.
class WatchWorkoutTab extends ConsumerWidget {
  const WatchWorkoutTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final switches = ref.watch(watchLayoutProvider).switches;
    final notifier = ref.read(watchLayoutProvider.notifier);
    // RPE follows the phone's own switch: the watch cannot record it alone.
    final phoneRpe = ref.watch(rpeEnabledProvider);

    return HxSettingsCard(
      children: [
        for (final row in _rows) ...[
          HxSettingsTile(
            key: ValueKey('row-${row.id}'),
            icon: row.icon,
            label: row.label,
            subtitle: row.id == 'rpe' && !phoneRpe
                ? 'Off in workout settings'
                : row.subtitle,
            trailing: Switch(
              value: row.read(switches) && (row.id != 'rpe' || phoneRpe),
              onChanged: row.id == 'rpe' && !phoneRpe
                  ? null
                  : (on) => notifier.edit(
                      (l) => l.copyWith(switches: row.write(l.switches, on)),
                    ),
            ),
          ),
          const HxSettingsDivider(),
        ],
        const HxSettingsTile(
          key: ValueKey('row-fixed'),
          icon: Icons.lock_outline_rounded,
          label: 'Weight, reps and Log set',
          subtitle: 'Always shown',
        ),
      ],
    );
  }
}
