import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/settings/application/first_weekday_provider.dart';
import 'package:herculex/features/workouts/application/performance_hint_mode_provider.dart';
import 'package:herculex/features/workouts/application/rest_timer_controller.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';
import 'package:herculex/features/workouts/data/workout_quick_action_settings.dart';
import 'package:herculex/features/workouts/domain/workout_sound.dart';
import 'package:herculex/services/platform/workout_sound_player.dart';

/// Every workout option, grouped. Settings → Workouts and the sheet opened by
/// the ⚙ in a running workout both show this widget, and every row reads and
/// writes the same provider, so the two places cannot disagree.
class WorkoutOptionSections extends ConsumerWidget {
  const WorkoutOptionSections({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restTimerOn = ref.watch(restTimerEnabledProvider);
    final restSeconds = ref.watch(defaultRestTimerProvider);
    final timerSound = ref.watch(restTimerSoundProvider);
    final checkSound = ref.watch(checkSetSoundProvider);
    final volume = ref.watch(workoutSoundVolumeProvider);
    final isMetric = ref.watch(unitsProvider) == MeasurementUnit.metric;
    final weightFormat = ref.watch(weightFormatProvider);
    final quickLoadStepKg = ref.watch(quickLoadStepProvider);
    final firstWeekday = ref.watch(firstWeekdayProvider);
    final rest = ref.watch(notificationSettingsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const HxSectionHeader('Rest timer'),
        const SizedBox(height: 10),
        HxSettingsCard(
          children: [
            HxSettingsTile(
              icon: Icons.timer_outlined,
              label: 'Default rest',
              subtitle: 'When an exercise has no rest of its own',
              trailing: _Value(_fmtDuration(restSeconds)),
              onTap: () => _pickRest(context, ref, restSeconds),
            ),
            const HxSettingsDivider(),
            HxSettingsTile(
              icon: Icons.timer_off_outlined,
              label: 'Rest timer',
              subtitle: 'Count down after each completed set',
              trailing: Switch(
                value: restTimerOn,
                onChanged: (v) =>
                    ref.read(restTimerEnabledProvider.notifier).set(v),
              ),
            ),
            const HxSettingsDivider(),
            HxSettingsTile(
              icon: Icons.format_list_numbered_rounded,
              label: 'Rest between sets',
              subtitle: 'Before the next set or superset round',
              trailing: Switch(
                value: restTimerOn && ref.watch(restBetweenSetsProvider),
                onChanged: restTimerOn
                    ? (v) => ref.read(restBetweenSetsProvider.notifier).set(v)
                    : null,
              ),
            ),
            const HxSettingsDivider(),
            HxSettingsTile(
              icon: Icons.low_priority_rounded,
              label: 'Rest between exercises',
              subtitle: 'After the last set, before the next exercise',
              trailing: Switch(
                value: restTimerOn && ref.watch(restBetweenExercisesProvider),
                onChanged: restTimerOn
                    ? (v) =>
                          ref.read(restBetweenExercisesProvider.notifier).set(v)
                    : null,
              ),
            ),
            const HxSettingsDivider(),
            HxSettingsTile(
              icon: Icons.notifications_active_outlined,
              label: 'Rest finished alert',
              subtitle:
                  'A buzz on your watch if it follows the workout, '
                  'otherwise a notification on your phone',
              trailing: Switch(
                value: restTimerOn && rest.restTimerAlertsEnabled,
                onChanged: restTimerOn
                    ? (v) => ref
                          .read(notificationSettingsProvider.notifier)
                          .setRestTimerAlertsEnabled(v)
                    : null,
              ),
            ),
            const HxSettingsDivider(),
            HxSettingsTile(
              icon: Icons.volume_up_outlined,
              label: 'Timer sound',
              subtitle: 'Plays in the app when a rest ends',
              trailing: _Value(timerSound.label),
              onTap: () => _pickTimerSound(context, ref, timerSound),
            ),
            const HxSettingsDivider(),
            _VolumeRow(
              volume: volume,
              silent: timerSound == RestTimerSound.off && !checkSound,
            ),
          ],
        ),
        const SizedBox(height: 24),
        const HxSectionHeader('Logging sets'),
        const SizedBox(height: 10),
        HxSettingsCard(
          children: [
            HxSettingsTile(
              icon: Icons.check_circle_outline_rounded,
              label: 'Check-set sound',
              subtitle: 'A soft tick when you check a set off',
              trailing: Switch(
                value: checkSound,
                onChanged: (v) =>
                    ref.read(checkSetSoundProvider.notifier).set(v),
              ),
            ),
            const HxSettingsDivider(),
            HxSettingsTile(
              icon: Icons.emoji_events_outlined,
              label: 'Live PR alert',
              subtitle: 'Celebrate a personal record the moment you log it',
              trailing: Switch(
                value: ref.watch(livePrAlertProvider),
                onChanged: (v) => ref.read(livePrAlertProvider.notifier).set(v),
              ),
            ),
            const HxSettingsDivider(),
            HxSettingsTile(
              icon: Icons.speed_rounded,
              label: 'RPE',
              subtitle: 'Rate the effort of each set',
              trailing: Switch(
                value: ref.watch(rpeEnabledProvider),
                onChanged: (v) => ref.read(rpeEnabledProvider.notifier).set(v),
              ),
            ),
            const HxSettingsDivider(),
            HxSettingsTile(
              icon: Icons.swap_vert_rounded,
              label: 'Superset auto-scroll',
              subtitle:
                  'Jumps to the next exercise of a superset after each set',
              trailing: Switch(
                value: ref.watch(supersetAutoScrollProvider),
                onChanged: (v) =>
                    ref.read(supersetAutoScrollProvider.notifier).set(v),
              ),
            ),
            const HxSettingsDivider(),
            HxSettingsTile(
              icon: Icons.history_toggle_off,
              label: 'Performance hint',
              subtitle: "Last session's numbers, or a suggested next target",
              trailing: SegmentedButton<PerformanceHintMode>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(
                    value: PerformanceHintMode.last,
                    label: Text('Last'),
                  ),
                  ButtonSegment(
                    value: PerformanceHintMode.next,
                    label: Text('Next'),
                  ),
                ],
                selected: {ref.watch(performanceHintModeProvider)},
                onSelectionChanged: (selection) => ref
                    .read(performanceHintModeProvider.notifier)
                    .set(selection.first),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        const HxSectionHeader('Units & display'),
        const SizedBox(height: 10),
        HxSettingsCard(
          children: [
            HxSettingsTile(
              icon: Icons.straighten_outlined,
              label: 'Metric units',
              subtitle: isMetric ? 'Weights in kg' : 'Weights in lb',
              trailing: Switch(
                value: isMetric,
                onChanged: (_) => ref.read(unitsProvider.notifier).toggle(),
              ),
            ),
            const HxSettingsDivider(),
            HxSettingsTile(
              icon: Icons.add_circle_outline,
              label: 'Quick load step',
              subtitle: 'Used by the notification load actions',
              trailing: _Value(weightFormat.format(quickLoadStepKg)),
              onTap: () => _pickQuickLoadStep(
                context,
                ref,
                quickLoadStepKg,
                weightFormat,
              ),
            ),
            const HxSettingsDivider(),
            HxSettingsTile(
              icon: Icons.light_mode_outlined,
              label: 'Keep screen awake',
              subtitle: 'Stop the screen sleeping during a workout',
              trailing: Switch(
                value: ref.watch(keepAwakeProvider),
                onChanged: (v) => ref.read(keepAwakeProvider.notifier).set(v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        const HxSectionHeader('Calendar'),
        const SizedBox(height: 10),
        HxSettingsCard(
          children: [
            HxSettingsTile(
              icon: Icons.calendar_view_week_rounded,
              label: 'First day of the week',
              subtitle: 'Week strips, calendars and weekly stats start here',
              trailing: _Value(_weekdayNames[firstWeekday - 1]),
              onTap: () => _pickFirstWeekday(context, ref, firstWeekday),
            ),
          ],
        ),
      ],
    );
  }
}

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String _fmtDuration(int seconds) {
  if (seconds < 60) return '${seconds}s';
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return s == 0 ? '${m}m' : '${m}m ${s}s';
}

/// A row's current value with a chevron, for rows that open a picker.
class _Value extends StatelessWidget {
  const _Value(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: hx.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 4),
        Icon(Icons.chevron_right, color: hx.onSurfaceVariant),
      ],
    );
  }
}

/// The volume of every workout sound. Letting go of the slider plays the
/// chosen rest sound, or a chime if none is chosen, so the level can be
/// judged by ear.
class _VolumeRow extends ConsumerWidget {
  const _VolumeRow({required this.volume, required this.silent});

  final double volume;

  /// Neither sound is on, so there is nothing for the level to apply to.
  final bool silent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(workoutSoundVolumeProvider.notifier);
    return HxSettingsTile(
      icon: Icons.graphic_eq_rounded,
      label: 'Sound volume',
      subtitle: silent ? 'Turn on a sound to use it' : null,
      trailing: SizedBox(
        width: 170,
        child: Slider(
          value: volume,
          onChanged: silent ? null : notifier.set,
          onChangeEnd: silent
              ? null
              : (v) {
                  final sound =
                      ref.read(restTimerSoundProvider).sound ??
                      WorkoutSound.timerChime;
                  ref.read(workoutSoundPlayerProvider).play(sound, volume: v);
                },
        ),
      ),
    );
  }
}

// ── Pickers ────────────────────────────────────────────────────────────────

Future<void> _pickRest(BuildContext context, WidgetRef ref, int current) {
  const seconds = [30, 45, 60, 90, 120, 150, 180, 240, 300];
  return _showPicker<int>(
    context,
    title: 'Default rest',
    current: current,
    options: [for (final s in seconds) (s, _fmtDuration(s))],
    onSelect: ref.read(defaultRestTimerProvider.notifier).set,
  );
}

Future<void> _pickTimerSound(
  BuildContext context,
  WidgetRef ref,
  RestTimerSound current,
) {
  return _showPicker<RestTimerSound>(
    context,
    title: 'Timer sound',
    current: current,
    options: [for (final s in RestTimerSound.values) (s, s.label)],
    onSelect: (choice) async {
      await ref.read(restTimerSoundProvider.notifier).set(choice);
      final sound = choice.sound;
      if (sound != null) {
        await ref
            .read(workoutSoundPlayerProvider)
            .play(sound, volume: ref.read(workoutSoundVolumeProvider));
      }
    },
  );
}

Future<void> _pickQuickLoadStep(
  BuildContext context,
  WidgetRef ref,
  double currentKg,
  WeightFormat weightFormat,
) {
  final stepsKg = weightFormat.isMetric
      ? const [1.25, 2.5, 5.0, 10.0]
      : [Units.lbToKg(2.5), Units.lbToKg(5), Units.lbToKg(10)];
  return _showPicker<double>(
    context,
    title: 'Quick load step',
    current: stepsKg.firstWhere(
      (s) => (s - currentKg).abs() < 0.001,
      orElse: () => currentKg,
    ),
    options: [for (final s in stepsKg) (s, weightFormat.format(s))],
    onSelect: ref.read(quickLoadStepProvider.notifier).set,
  );
}

Future<void> _pickFirstWeekday(
  BuildContext context,
  WidgetRef ref,
  int current,
) {
  return _showPicker<int>(
    context,
    title: 'First day of the week',
    current: current,
    options: [
      for (var d = DateTime.monday; d <= DateTime.sunday; d++)
        (d, _weekdayNames[d - 1]),
    ],
    onSelect: ref.read(firstWeekdayProvider.notifier).set,
  );
}

Future<void> _showPicker<T>(
  BuildContext context, {
  required String title,
  required T current,
  required List<(T, String)> options,
  required Future<void> Function(T) onSelect,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final hx = ctx.hx;
      return Container(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).padding.bottom + 8),
        decoration: BoxDecoration(
          color: hx.surfaceContainer,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: hx.outlineVariant)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 4),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: hx.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Text(
                title,
                style: Theme.of(
                  ctx,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final (value, label) in options)
                      ListTile(
                        title: Text(label),
                        trailing: value == current
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: hx.primary,
                              )
                            : null,
                        tileColor: value == current
                            ? hx.primary.withValues(alpha: 0.08)
                            : null,
                        onTap: () async {
                          await onSelect(value);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
