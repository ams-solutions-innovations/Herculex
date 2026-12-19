import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/nutrition/application/meal_slots_provider.dart';
import 'package:herculex/features/settings/presentation/widgets/appearance_toggles.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in_notification.dart';

part 'notification_settings_view/_helpers.part.dart';

/// Consent disclosure for the weekly report. Names the processor on purpose:
/// consent to send health aggregates to a third party needs it (an exception
/// to the KB-03 "Herculex AI only" copy rule; wording awaits owner sign-off).
const _weeklyReportDisclosure =
    'A numeric summary of your week is processed by Herculex AI '
    '(powered by Google Gemini) to write the summary.';

class NotificationSettingsView extends ConsumerWidget {
  const NotificationSettingsView({super.key});

  Future<void> _pickMealTime(
    BuildContext context,
    WidgetRef ref,
    String slotKey,
    String currentTimeHHMM,
  ) async {
    final parts = currentTimeHHMM.split(':');
    final initialHour = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 12 : 12;
    final initialMinute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;

    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initialHour, minute: initialMinute),
    );

    if (picked != null) {
      final h = picked.hour.toString().padLeft(2, '0');
      final m = picked.minute.toString().padLeft(2, '0');
      await ref
          .read(notificationSettingsProvider.notifier)
          .setMealTime(slotKey, '$h:$m');
    }
  }

  Future<void> _pickDailyLogTime(
    BuildContext context,
    WidgetRef ref,
    String currentTimeHHMM,
  ) async {
    final parts = currentTimeHHMM.split(':');
    final initialHour = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 21 : 21;
    final initialMinute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;

    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initialHour, minute: initialMinute),
    );

    if (picked != null) {
      final h = picked.hour.toString().padLeft(2, '0');
      final m = picked.minute.toString().padLeft(2, '0');
      await ref
          .read(notificationSettingsProvider.notifier)
          .setDailyLogTime('$h:$m');
    }
  }

  Future<void> _pickWeeklyReportTime(
    BuildContext context,
    WidgetRef ref,
    String currentTimeHHMM,
  ) async {
    final parts = currentTimeHHMM.split(':');
    final initialHour = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 18 : 18;
    final initialMinute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;

    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initialHour, minute: initialMinute),
    );

    if (picked != null) {
      final h = picked.hour.toString().padLeft(2, '0');
      final m = picked.minute.toString().padLeft(2, '0');
      await ref
          .read(notificationSettingsProvider.notifier)
          .setWeeklyReportTime('$h:$m');
    }
  }

  Future<void> _pickSleepCheckInTime(
    BuildContext context,
    WidgetRef ref,
    String currentTimeHHMM,
  ) async {
    // Taken before the await: the page may be gone by the time it finishes.
    final notices = AppNotice.of(context);
    final notifier = ref.read(notificationSettingsProvider.notifier);
    final current = checkInMinute(currentTimeHHMM);

    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked == null) return;

    if (picked.hour * 60 + picked.minute > checkInLatestMinute) {
      notices.show(
        'The check-in can be at 12:00 at the latest.',
        kind: AppNoticeKind.info,
      );
    }
    final h = picked.hour.toString().padLeft(2, '0');
    final m = picked.minute.toString().padLeft(2, '0');
    await notifier.setSleepCheckInTime('$h:$m');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(notificationSettingsProvider);
    final notifier = ref.read(notificationSettingsProvider.notifier);
    final mealSlots = ref.watch(mealSlotsProvider);
    final theme = Theme.of(context);

    return HxScreenShell(
      title: 'Notifications',
      children: [
        Text(
          'Control push reminders and background notifications for your meals, fasting, supplements, and workouts.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: context.hx.onSurfaceVariant,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 24),

        // ── Appearance Section ─────────────────────────────────────────────
        const HxSectionHeader('Appearance'),
        const SizedBox(height: 10),
        const HxSettingsCard(
          children: [
            HxSettingsTile(
              icon: Icons.notifications_active_outlined,
              label: 'Notification Theme',
              subtitle: 'In-app banner color theme (Dark, Light, App theme)',
              trailing: NotificationStyleToggle(),
            ),
          ],
        ),
        const SizedBox(height: 24),

        // ── Meals Section ──────────────────────────────────────────────────
        HxSectionHeader('Meals'),
        const SizedBox(height: 10),
        HxSettingsCard(
          children: [
            _SettingsSwitchTile(
              icon: Icons.restaurant_menu_rounded,
              title: 'Meal Reminders',
              subtitle: 'Send reminders for scheduled meal slots',
              value: settings.mealRemindersEnabled,
              onChanged: notifier.setMealRemindersEnabled,
            ),
            if (settings.mealRemindersEnabled) ...[
              const HxSettingsDivider(),
              for (final slot in mealSlots) ...[
                _MealSlotRow(
                  icon: slot.icon,
                  label: slot.label,
                  timeHHMM: settings.mealTimeFor(slot.key),
                  isEnabled: settings.isMealEnabled(slot.key),
                  onToggle: (val) => notifier.setMealSlotEnabled(slot.key, val),
                  onPickTime: () => _pickMealTime(
                    context,
                    ref,
                    slot.key,
                    settings.mealTimeFor(slot.key),
                  ),
                ),
                if (slot != mealSlots.last) const HxSettingsDivider(),
              ],
            ],
          ],
        ),
        const SizedBox(height: 24),

        // ── Fasting Section ────────────────────────────────────────────────
        HxSectionHeader('Fasting'),
        const SizedBox(height: 10),
        HxSettingsCard(
          children: [
            _SettingsSwitchTile(
              icon: Icons.timer_outlined,
              title: 'Fasting Goal Reached',
              subtitle: 'Alert when your target fast window is achieved',
              value: settings.fastingGoalReachedEnabled,
              onChanged: notifier.setFastingGoalReachedEnabled,
            ),
            const HxSettingsDivider(),
            _SettingsSwitchTile(
              icon: Icons.calendar_month_outlined,
              title: 'Fasting Schedule Reminders',
              subtitle: 'Reminders when scheduled fast windows begin',
              value: settings.fastingScheduleRemindersEnabled,
              onChanged: notifier.setFastingScheduleRemindersEnabled,
            ),
          ],
        ),
        const SizedBox(height: 24),

        // ── Supplements Section ────────────────────────────────────────────
        HxSectionHeader('Supplements'),
        const SizedBox(height: 10),
        HxSettingsCard(
          children: [
            _SettingsSwitchTile(
              icon: Icons.medication_outlined,
              title: 'Daily Supplement Reminders',
              subtitle: 'Remind at times configured on your supplements',
              value: settings.supplementRemindersEnabled,
              onChanged: notifier.setSupplementRemindersEnabled,
            ),
            const HxSettingsDivider(),
            _SettingsSwitchTile(
              icon: Icons.fitness_center_rounded,
              title: 'Post-Workout Supplements',
              subtitle: 'Prompt for post-workout supplements when workout ends',
              value: settings.postWorkoutSupplementEnabled,
              onChanged: notifier.setPostWorkoutSupplementEnabled,
            ),
          ],
        ),
        const SizedBox(height: 24),

        // ── Workouts Section ───────────────────────────────────────────────
        HxSectionHeader('Workouts'),
        const SizedBox(height: 10),
        HxSettingsCard(
          children: [
            _SettingsSwitchTile(
              icon: Icons.play_circle_outline_rounded,
              title: 'Live Workout Notification',
              subtitle:
                  'Ongoing tray notification with live timer & quick logging',
              value: settings.activeWorkoutBannerEnabled,
              onChanged: notifier.setActiveWorkoutBannerEnabled,
            ),
            const HxSettingsDivider(),
            _SettingsSwitchTile(
              icon: Icons.hourglass_bottom_rounded,
              title: 'Rest Timer Alerts',
              subtitle: 'Alert and sound when rest interval ends',
              value: settings.restTimerAlertsEnabled,
              onChanged: notifier.setRestTimerAlertsEnabled,
            ),
          ],
        ),
        const SizedBox(height: 24),

        // ── Daily Habits Section ───────────────────────────────────────────
        HxSectionHeader('Daily Habits & Log'),
        const SizedBox(height: 10),
        HxSettingsCard(
          children: [
            _SettingsSwitchTile(
              icon: Icons.fact_check_outlined,
              title: 'Evening Log Reminder',
              subtitle: 'Remind to log missing meals and review daily stats',
              value: settings.dailyLogReminderEnabled,
              onChanged: notifier.setDailyLogReminderEnabled,
            ),
            if (settings.dailyLogReminderEnabled) ...[
              const HxSettingsDivider(),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.access_time_rounded,
                      size: 20,
                      color: context.hx.onSurfaceVariant,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Reminder Time',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'When to trigger the evening reminder',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: context.hx.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: () => _pickDailyLogTime(
                        context,
                        ref,
                        settings.dailyLogTimeHHMM,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: context.hx.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: context.hx.primary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          settings.dailyLogTimeHHMM,
                          style: TextStyle(
                            color: context.hx.primary,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),

        // ── Weekly Report (opt-in for the Sunday notification and the AI
        // summary; D-07/D-08) ─────────────────────────────────────────────
        HxSettingsCard(
          children: [
            _SettingsSwitchTile(
              icon: Icons.insights_outlined,
              title: 'Weekly report',
              subtitle:
                  'Sundays at ${settings.weeklyReportTimeHHMM}. $_weeklyReportDisclosure',
              value: settings.weeklyReportEnabled,
              onChanged: notifier.setWeeklyReportEnabled,
            ),
            if (settings.weeklyReportEnabled) ...[
              const HxSettingsDivider(),
              _TimePillRow(
                label: 'Report Time',
                caption: 'When to send the weekly report notification',
                timeHHMM: settings.weeklyReportTimeHHMM,
                onTap: () => _pickWeeklyReportTime(
                  context,
                  ref,
                  settings.weeklyReportTimeHHMM,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),

        // ── Tonight's sleep outlook: one alert, two hours before the usual
        // bedtime. The text is built on this phone from the day's logs. ─────
        HxSettingsCard(
          children: [
            _SettingsSwitchTile(
              icon: Icons.bedtime_outlined,
              title: "Tonight's sleep outlook",
              subtitle:
                  'Two hours before your usual bedtime, what your day means '
                  'for tonight.',
              value: settings.sleepOutlookEnabled,
              onChanged: notifier.setSleepOutlookEnabled,
            ),
            const HxSettingsDivider(),
            _SettingsSwitchTile(
              icon: Icons.wb_sunny_outlined,
              title: 'Morning check-in',
              subtitle: 'Asks how you slept. Press and hold it to answer.',
              value: settings.sleepCheckInEnabled,
              onChanged: notifier.setSleepCheckInEnabled,
            ),
            const HxSettingsDivider(),
            _SettingsSwitchTile(
              icon: Icons.auto_stories_outlined,
              title: 'Morning story',
              subtitle: settings.sleepCheckInEnabled
                  ? "Today's one thing opens after you rate your night."
                  : "Today's one thing, once a morning.",
              value: settings.coachStoryEnabled,
              onChanged: notifier.setCoachStoryEnabled,
            ),
            if (settings.sleepCheckInEnabled || settings.coachStoryEnabled) ...[
              const HxSettingsDivider(),
              _TimePillRow(
                label: settings.sleepCheckInEnabled
                    ? 'Check-in time'
                    : 'Morning time',
                caption: 'Noon at the latest',
                timeHHMM: settings.sleepCheckInTimeHHMM,
                onTap: () => _pickSleepCheckInTime(
                  context,
                  ref,
                  settings.sleepCheckInTimeHHMM,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
