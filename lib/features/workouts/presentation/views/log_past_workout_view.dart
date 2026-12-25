import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/past_workouts_repository.dart';
import 'package:herculex/features/workouts/domain/past_workout.dart';
import 'package:herculex/features/workouts/presentation/dialogs/duration_picker_dialog.dart';
import 'package:herculex/features/workouts/presentation/views/active_workout_view.dart';
import 'package:intl/intl.dart';

/// A short form for a workout that already happened.
class LogPastWorkoutView extends ConsumerStatefulWidget {
  const LogPastWorkoutView({super.key});

  @override
  ConsumerState<LogPastWorkoutView> createState() => _LogPastWorkoutViewState();
}

class _LogPastWorkoutViewState extends ConsumerState<LogPastWorkoutView> {
  static const _defaultMinutes = 60;

  final _kcal = TextEditingController();
  WorkoutStyle _style = WorkoutStyle.strength;
  late DateTime _start = defaultPastStart(ref.read(clockProvider).now());
  int _minutes = _defaultMinutes;
  String? _problem;
  bool _saving = false;

  @override
  void dispose() {
    _kcal.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final now = ref.read(clockProvider).now();
    final day = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
    );
    if (day == null || !mounted) return;
    setState(() {
      _start = DateTime(
        day.year,
        day.month,
        day.day,
        _start.hour,
        _start.minute,
      );
      _problem = null;
    });
  }

  Future<void> _pickTime() async {
    FocusScope.of(context).unfocus();
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start),
    );
    if (time == null || !mounted) return;
    setState(() {
      _start = DateTime(
        _start.year,
        _start.month,
        _start.day,
        time.hour,
        time.minute,
      );
      _problem = null;
    });
  }

  Future<void> _pickDuration() async {
    FocusScope.of(context).unfocus();
    final minutes = await DurationPickerDialog.show(
      context,
      initialMinutes: _minutes,
    );
    if (minutes == null || !mounted) return;
    setState(() {
      _minutes = minutes;
      _problem = null;
    });
  }

  /// Saves the workout. With [addExercises] the editor History uses opens on
  /// it before the form closes.
  Future<void> _save({required bool addExercises}) async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    final problem = pastWorkoutProblem(
      startedAt: _start,
      minutes: _minutes,
      kcalText: _kcal.text,
      now: ref.read(clockProvider).now(),
    );
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    setState(() => _saving = true);
    Haptics.light();
    final kcal = parseKcal(_kcal.text);
    final repo = ref.read(pastWorkoutsRepositoryProvider);
    final navigator = Navigator.of(context);
    final router = GoRouter.of(context);
    final int id;
    try {
      id = await repo.log(
        style: _style,
        startedAt: _start,
        length: Duration(minutes: _minutes),
        caloriesKcal: kcal,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _problem = 'Could not save the workout. Please try again.';
      });
      return;
    }
    // The workout is saved from here on: a retry would log it twice.
    var closed = true;
    if (addExercises) {
      try {
        await _editExercises(navigator, repo, id);
        await repo.closeExercises(id, caloriesKcal: kcal);
      } catch (_) {
        closed = false;
      }
    }
    if (!mounted) return;
    AppNotice.show(
      context,
      closed
          ? 'Workout logged.'
          : 'The workout is saved, but check its sets in History.',
      kind: closed ? AppNoticeKind.success : AppNoticeKind.error,
    );
    router.pop();
  }

  /// Opens the editor History uses and returns once it has left the screen: its
  /// fields save as they are taken down, which is after the pop.
  Future<void> _editExercises(
    NavigatorState navigator,
    PastWorkoutsRepository repo,
    int sessionId,
  ) async {
    final session = await ref
        .read(workoutsRepositoryProvider)
        .watchSession(sessionId)
        .first;
    final editor = MaterialPageRoute<void>(
      builder: (_) =>
          Scaffold(body: ActiveWorkoutView(session: session, isEditMode: true)),
    );
    // iOS may end an app in the background without asking it again.
    final leaving = AppLifecycleListener(
      onInactive: () => unawaited(repo.tickFilledSets(sessionId)),
    );
    try {
      await navigator.push(editor);
      await editor.completed;
    } finally {
      leaving.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = context.hx.onSurfaceVariant;
    return HxScreenShell(
      title: 'Log past workout',
      children: [
        const HxSectionHeader('Type'),
        const SizedBox(height: HxSpace.x2),
        Wrap(
          spacing: HxSpace.x2,
          runSpacing: HxSpace.x2,
          children: [
            for (final style in WorkoutStyle.values)
              ChoiceChip(
                key: ValueKey('past-style-${style.name}'),
                label: Text('${style.icon} ${style.label}'),
                selected: _style == style,
                onSelected: (_) => setState(() => _style = style),
              ),
          ],
        ),
        const SizedBox(height: HxSpace.x5),
        const HxSectionHeader('When'),
        const SizedBox(height: HxSpace.x2),
        HxSettingsCard(
          children: [
            HxSettingsTile(
              key: const ValueKey('past-date'),
              icon: Icons.calendar_today_rounded,
              label: 'Date',
              trailing: Text(DateFormat('EEE, d MMM y').format(_start)),
              onTap: _pickDate,
            ),
            const HxSettingsDivider(),
            HxSettingsTile(
              key: const ValueKey('past-time'),
              icon: Icons.schedule_rounded,
              label: 'Started at',
              trailing: Text(formatClockTime(context, _start)),
              onTap: _pickTime,
            ),
            const HxSettingsDivider(),
            HxSettingsTile(
              key: const ValueKey('past-duration'),
              icon: Icons.timelapse_rounded,
              label: 'Duration',
              trailing: Text('$_minutes min'),
              onTap: _pickDuration,
            ),
          ],
        ),
        const SizedBox(height: HxSpace.x5),
        TextField(
          key: const ValueKey('past-kcal'),
          controller: _kcal,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) {
            if (_problem != null) setState(() => _problem = null);
          },
          decoration: const InputDecoration(
            labelText: 'Calories (optional)',
            suffixText: 'kcal',
            helperText: 'Left empty, it is estimated from your sets.',
          ),
        ),
        if (_problem != null) ...[
          const SizedBox(height: HxSpace.x3),
          Text(
            _problem!,
            key: const ValueKey('past-problem'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: HxSpace.x6),
        PremiumButton(
          text: 'Log workout',
          icon: Icons.check_rounded,
          expand: true,
          onTap: () => _save(addExercises: false),
        ),
        const SizedBox(height: HxSpace.x3),
        PremiumButton(
          text: 'Add exercises and sets',
          icon: Icons.fitness_center_rounded,
          isPrimary: false,
          expand: true,
          onTap: () => _save(addExercises: true),
        ),
        const SizedBox(height: HxSpace.x2),
        Text(
          'This saves the workout and opens the editor. Every set you give '
          'reps, time or distance counts as done.',
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: HxSpace.x8),
      ],
    );
  }
}
