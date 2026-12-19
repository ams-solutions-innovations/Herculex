import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/application/wake_alarm_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/wake_alarm.dart';
import 'package:herculex/features/sleep/domain/wake_alarm_copy.dart';
import 'package:herculex/features/sleep/domain/wake_time_recommender.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_alarm_access_sheet.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_cycle_waves.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';
import 'package:herculex/services/platform/alarm_service.dart';

/// Tonight's wake-up: the time the app recommends, or one the person picks
/// with feedback on how it sits against their sleep cycles. Nothing is set
/// until they tap the button.
class SleepWakeAlarmCard extends ConsumerStatefulWidget {
  const SleepWakeAlarmCard({super.key, required this.kind});

  /// Whether the phone rings or only reminds. Never [AlarmKind.none]: the page
  /// leaves the card out then.
  final AlarmKind kind;

  @override
  ConsumerState<SleepWakeAlarmCard> createState() => _SleepWakeAlarmCardState();
}

class _SleepWakeAlarmCardState extends ConsumerState<SleepWakeAlarmCard> {
  WakeAlarmMode? _picked;
  DateTime? _own;
  bool _windDown = true;
  bool _busy = false;

  bool get _isReminder => widget.kind == AlarmKind.reminder;

  /// The pick, kept inside what the waves can show.
  DateTime _clampOwn(DateTime asleepAt, DateTime t) {
    final minutes = t
        .difference(asleepAt)
        .inMinutes
        .clamp(SleepCycleWaves.minMinutes, SleepCycleWaves.maxMinutes);
    return asleepAt.add(Duration(minutes: minutes));
  }

  Future<void> _pickTime(DateTime asleepAt, DateTime current) async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    setState(() {
      _own = _clampOwn(
        asleepAt,
        nextClockTime(asleepAt, time.hour * 60 + time.minute),
      );
    });
  }

  Future<void> _set({
    required DateTime alarm,
    required WakeAlarmMode mode,
    required DateTime bedtime,
    required DateTime? windDownAt,
    required bool use24h,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    final notices = AppNotice.of(context);
    final controller = ref.read(wakeAlarmProvider.notifier);
    final tint = _hex(context.hx.primary);
    try {
      var access = await ref.read(alarmServiceProvider).access();
      if (access != AlarmAccess.granted) {
        if (!mounted) return;
        access =
            await SleepAlarmAccessSheet.show(context, kind: widget.kind) ??
            AlarmAccess.notGranted;
      }
      if (access != AlarmAccess.granted) {
        notices.show(
          _isReminder
              ? 'Not set. Your phone is not letting Herculex send it.'
              : 'Not set. Your phone is not letting Herculex ring.',
          kind: AppNoticeKind.info,
        );
        return;
      }
      if (mode == WakeAlarmMode.own) {
        unawaited(controller.rememberOwnTime(alarm.hour * 60 + alarm.minute));
      }
      final outcome = await controller.set(
        alarm: alarm,
        mode: mode,
        title: _isReminder ? 'Wake-up reminder' : 'Wake up',
        body: 'How did you sleep? Tap to rate it.',
        openLabel: 'Rate your sleep',
        windDownAt: _windDown ? windDownAt : null,
        windDownBody: 'Bed by ${clockText(bedtime, use24h: use24h)}',
        tintHex: tint,
      );
      Haptics.medium();
      notices.show(
        switch (outcome) {
          AlarmOutcome.set =>
            _isReminder
                ? 'Reminder set for ${clockText(alarm, use24h: use24h)}.'
                : 'Alarm set for ${clockText(alarm, use24h: use24h)}.',
          AlarmOutcome.setApproximately =>
            'Set, but your phone may ring a few minutes late. Exact alarms are '
                'off for Herculex in your phone settings.',
          AlarmOutcome.refused => 'Could not set it. Please try again.',
        },
        kind: outcome == AlarmOutcome.refused
            ? AppNoticeKind.error
            : AppNoticeKind.success,
      );
    } on Object {
      notices.show(
        'Could not set it. Please try again.',
        kind: AppNoticeKind.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _takeBack() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(wakeAlarmProvider.notifier).clear();
      Haptics.selection();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final now = ref.watch(clockProvider).now();
    final use24h = ref.watch(use24HourClockProvider);
    final needHours = ref.watch(sleepTargetHoursProvider);
    final rec = ref.watch(wakeRecommendationProvider).valueOrNull;
    final current = ref.watch(wakeAlarmProvider);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 11,
      height: 1.35,
    );

    // In bed at the recommended time, or now when that has passed.
    final bedtime = rec != null && rec.bedtime.isAfter(now)
        ? rec.bedtime
        : ceilToFive(now);
    final latency =
        rec?.latencyMinutes ?? SleepIntelligenceParams.outlookLatencyMin;
    final asleepAt = bedtime.add(Duration(minutes: latency));
    final mode = rec == null
        ? WakeAlarmMode.own
        : (_picked ?? WakeAlarmMode.recommended);
    final own = _clampOwn(
      asleepAt,
      _own ??
          switch (ref.read(wakeAlarmStoreProvider).ownMinuteOfDay) {
            final minute? => nextClockTime(asleepAt, minute),
            null => rec?.alarm ?? asleepAt.add(const Duration(minutes: 450)),
          },
    );
    final alarm = mode == WakeAlarmMode.recommended ? rec!.alarm : own;

    final feedback = wakeFeedback(
      alarm: alarm,
      bedtime: bedtime,
      latencyMin: latency,
      needHours: needHours,
      wakeBy: rec?.wakeBy,
    );
    final line = wakeFeedbackLine(
      feedback,
      use24h: use24h,
      needHours: needHours,
      kind: rec?.kind,
    );
    final showLine = mode == WakeAlarmMode.own || line.warn;
    final windDownAt = windDownAtFor(bedtime, now: now);
    final noun = _isReminder ? 'reminder' : 'alarm';

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SleepSectionTitle(_isReminder ? 'WAKE-UP REMINDER' : 'WAKE UP'),
          const SizedBox(height: 10),
          if (rec != null) ...[
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<WakeAlarmMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: WakeAlarmMode.recommended,
                    label: Text('Recommended'),
                  ),
                  ButtonSegment(
                    value: WakeAlarmMode.own,
                    label: Text('My own'),
                  ),
                ],
                selected: {mode},
                onSelectionChanged: (s) {
                  Haptics.selection();
                  setState(() => _picked = s.first);
                },
              ),
            ),
            const SizedBox(height: 14),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                clockText(alarm, use24h: use24h),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Bed ${clockText(bedtime, use24h: use24h)}'
                  ' · asleep ${clockText(asleepAt, use24h: use24h)}',
                  style: muted,
                ),
              ),
              if (mode == WakeAlarmMode.own)
                IconButton(
                  tooltip: 'Pick a time',
                  onPressed: () => _pickTime(asleepAt, alarm),
                  icon: const Icon(Icons.edit_rounded, size: 18),
                ),
            ],
          ),
          const SizedBox(height: 6),
          SleepCycleWaves(
            asleepAt: asleepAt,
            alarm: alarm,
            use24h: use24h,
            warn: line.warn,
            onChanged: mode == WakeAlarmMode.own
                ? (t) => setState(() => _own = t)
                : null,
          ),
          if (mode == WakeAlarmMode.recommended && rec != null) ...[
            const SizedBox(height: 4),
            Text(wakeRecommendationWhy(rec), style: muted),
          ],
          if (rec == null) ...[
            const SizedBox(height: 4),
            Text(
              'Nothing to base a recommendation on yet. Drag the handle to '
              'the time you want.',
              style: muted,
            ),
          ],
          if (showLine) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    line.warn
                        ? Icons.info_outline_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 14,
                    color: line.warn ? hx.warning : hx.success,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    line.text,
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
                  ),
                ),
              ],
            ),
          ],
          if (windDownAt != null)
            Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _windDown,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _windDown = v ?? false),
                title: Text(
                  'Remind me to wind down at ${clockText(windDownAt, use24h: use24h)}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
          if (_isReminder) ...[
            const SizedBox(height: 6),
            Text(
              "Won't ring if your phone is on silent. Set a clock alarm too.",
              style: muted,
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy
                  ? null
                  : () => _set(
                      alarm: alarm,
                      mode: mode,
                      bedtime: bedtime,
                      windDownAt: windDownAt,
                      use24h: use24h,
                    ),
              child: Text(current == null ? 'Set $noun' : 'Change $noun'),
            ),
          ),
          if (current != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_isReminder ? 'Reminder' : 'Alarm'} set for '
                    '${clockText(current.alarm, use24h: use24h)}. '
                    'Tap it when it goes off to rate your sleep.',
                    style: muted,
                  ),
                ),
                TextButton(
                  onPressed: _busy ? null : _takeBack,
                  child: const Text('Take it back'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// `#RRGGBB` for a theme colour, for the alarm's accent on the lock screen.
String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
