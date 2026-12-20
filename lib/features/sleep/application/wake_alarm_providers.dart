import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/onboarding/application/permission_providers.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/data/bedtime_reminder_scheduler.dart';
import 'package:herculex/features/sleep/data/device_calendar_events_source.dart';
import 'package:herculex/features/sleep/data/wake_alarm_store.dart';
import 'package:herculex/features/sleep/domain/calendar_first_event.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in_notification.dart';
import 'package:herculex/features/sleep/domain/sleep_latency.dart';
import 'package:herculex/features/sleep/domain/wake_alarm.dart';
import 'package:herculex/features/sleep/domain/wake_time_recommender.dart';
import 'package:herculex/services/platform/alarm_kit_alarm_service.dart';
import 'package:herculex/services/platform/alarm_service.dart';
import 'package:herculex/services/platform/notification_alarm_service.dart';
import 'package:herculex/services/platform/platform_alarm_service.dart';

/// Nights of recorded stages read for the time to fall asleep.
const _latencyNights = 14;

final wakeAlarmStoreProvider = Provider<WakeAlarmStore>(
  (ref) => WakeAlarmStore(ref.watch(sharedPreferencesProvider)),
);

/// How this phone wakes the person: AlarmKit, an alarm-clock alarm, a
/// notification, or nothing on a build that cannot.
final alarmServiceProvider = Provider<AlarmService>((ref) {
  final caps = ref.watch(platformCapabilitiesProvider);
  if (!caps.hasWakeAlarm) return const NoAlarmService();
  return PlatformAlarmService(
    alarmKit: AlarmKitAlarmService(),
    fallback: NotificationAlarmService(
      plugin: ref.watch(localNotificationsPluginProvider),
      capabilities: caps,
      permissions: ref.watch(appPermissionsProvider),
    ),
    canUseAlarmKit: caps.isIOS,
  );
});

/// Whether the phone rings it, only reminds, or cannot do either.
final alarmKindProvider = FutureProvider<AlarmKind>(
  (ref) => ref.watch(alarmServiceProvider).kind(),
);

/// Whether the phone has agreed. Read again after the person is asked.
final alarmAccessProvider = FutureProvider.autoDispose<AlarmAccess>(
  (ref) => ref.watch(alarmServiceProvider).access(),
);

/// Tomorrow's sessions, live.
final _tomorrowSessionsProvider = StreamProvider.autoDispose((ref) {
  final day = ref.watch(sleepDayProvider.select((d) => d.date));
  return ref
      .watch(scheduledWorkoutServiceProvider)
      .watchWorkoutsForDay(day.addDays(1));
});

/// When tomorrow's first session starts, if it has a time.
final firstSessionTomorrowProvider = FutureProvider.autoDispose<DateTime?>((
  ref,
) async {
  final day = ref.watch(sleepDayProvider.select((d) => d.date));
  final sessions = await ref.watch(_tomorrowSessionsProvider.future);
  return firstSessionStart(day.addDays(1), [
    for (final s in sessions)
      (status: s.schedule.status, startMinutes: s.schedule.startTimeMinutes),
  ]);
});

/// Where the phone's calendar events come from, or null where there is no
/// phone calendar (the web).
final calendarEventsSourceProvider = Provider<CalendarEventsSource?>(
  (ref) => ref.watch(platformCapabilitiesProvider).hasDeviceCalendar
      ? DeviceCalendarEventsSource()
      : null,
);

/// When tomorrow's first timed calendar event starts. It reads the calendar
/// only when the person has already agreed to that; it never asks, and a
/// calendar that cannot be read counts as no event.
final firstCalendarEventTomorrowProvider =
    FutureProvider.autoDispose<DateTime?>((ref) async {
      final source = ref.watch(calendarEventsSourceProvider);
      if (source == null || !await source.canRead()) return null;
      final tomorrow = ref
          .watch(sleepDayProvider.select((d) => d.date))
          .addDays(1);
      try {
        return firstCalendarEventStart(
          tomorrow,
          await source.slotsOn(tomorrow),
          now: ref.read(clockProvider).now(),
        );
      } on Exception catch (error) {
        // No title or time goes in the log: only what kind of failure it was.
        debugPrint('Calendar read for the alarm failed: ${error.runtimeType}');
        return null;
      }
    });

/// The bedtime and alarm the app recommends for tonight, or null when it
/// cannot say: it is not the evening, or there is neither a usual wake time
/// nor a session with a time to fit the alarm to.
final wakeRecommendationProvider =
    FutureProvider.autoDispose<WakeRecommendation?>((ref) async {
      final day = ref.watch(sleepDayProvider);
      if (!day.isEvening) return null;
      final report = await ref.watch(
        sleepIntelligenceProvider(formatIsoDay(day.date)).future,
      );
      final first = earlierFirstEvent(
        session: await ref.watch(firstSessionTomorrowProvider.future),
        calendar: await ref.watch(firstCalendarEventTomorrowProvider.future),
      );
      final by = chooseWakeBy(
        firstEvent: first?.time,
        firstEventKind: first?.kind ?? WakeAnchorKind.firstEvent,
        usualWake: report.outlook?.usualWake,
      );
      if (by == null) return null;
      final nights = await ref
          .watch(sleepRepositoryProvider)
          .recentNightSegments(_latencyNights);
      return recommendWake(
        wakeBy: by.time,
        kind: by.kind,
        needHours: ref.watch(sleepTargetHoursProvider),
        debtHours: report.debt.debtHours,
        latencyMin: fallAsleepMinutes(nights),
      );
    });

final wakeWindDownSchedulerProvider = Provider<BedtimeReminderScheduler>(
  (ref) =>
      BedtimeReminderScheduler(ref.watch(localNotificationsPluginProvider)),
);

/// The alarm that is set, if any. It changes only when the person sets or
/// takes back an alarm; nothing here sets one by itself.
class WakeAlarmController extends Notifier<WakeAlarmSetting?> {
  @override
  WakeAlarmSetting? build() =>
      ref.watch(wakeAlarmStoreProvider).read(ref.read(clockProvider).now());

  /// Sets the alarm for [alarm], replacing any earlier one. With [windDownAt]
  /// a wind-down reminder is set too, in the same tap. If the phone refuses
  /// the alarm, nothing stays set.
  Future<AlarmOutcome> set({
    required DateTime alarm,
    required WakeAlarmMode mode,
    required String title,
    required String body,
    required String openLabel,
    DateTime? windDownAt,
    String windDownBody = '',
    String? tintHex,
  }) async {
    final service = ref.read(alarmServiceProvider);
    final outcome = await service.schedule(
      AlarmRequest(
        at: alarm,
        title: title,
        body: body,
        openLabel: openLabel,
        payload: sleepCheckInPayload(formatIsoDay(alarm)),
        tintHex: tintHex,
      ),
    );
    if (outcome == AlarmOutcome.refused) {
      await clear();
      return outcome;
    }
    final windDown = ref.read(wakeWindDownSchedulerProvider);
    var windDownSet = windDownAt;
    if (windDownAt != null &&
        !await windDown.schedule(at: windDownAt, body: windDownBody)) {
      windDownSet = null;
    }
    final setting = WakeAlarmSetting(
      alarm: alarm,
      mode: mode,
      windDownAt: windDownSet,
    );
    await ref.read(wakeAlarmStoreProvider).save(setting);
    state = setting;
    return outcome;
  }

  /// Takes the alarm back, and the wind-down reminder that came with it.
  Future<void> clear() async {
    final earlier = state;
    await ref.read(alarmServiceProvider).cancel();
    if (earlier?.windDownAt != null) {
      await ref.read(wakeWindDownSchedulerProvider).cancel();
    }
    await ref.read(wakeAlarmStoreProvider).clear();
    state = null;
  }

  /// Remembers the time the person picked, for the picker to open on.
  Future<void> rememberOwnTime(int minuteOfDay) =>
      ref.read(wakeAlarmStoreProvider).saveOwnMinuteOfDay(minuteOfDay);
}

final wakeAlarmProvider =
    NotifierProvider<WakeAlarmController, WakeAlarmSetting?>(
      WakeAlarmController.new,
    );
