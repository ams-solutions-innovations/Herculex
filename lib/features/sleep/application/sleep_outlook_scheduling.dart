import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_intelligence_report.dart';

/// How long the evening alert waits for the day's report before it settles
/// for the generic text.
const _reportTimeout = Duration(seconds: 20);

/// Sets or clears tonight's sleep-outlook alert from what the app knows now.
/// Called after every health sync (D16), when the setting changes and when the
/// app comes back to the foreground; a failure leaves the alert as it was.
///
/// Held in a provider so a [Ref] and a `WidgetRef` can both call it:
/// `ref.read(sleepOutlookRescheduleProvider)()`.
final sleepOutlookRescheduleProvider = Provider<Future<void> Function()>((ref) {
  // Each call takes a number; a run that finds a newer one started while it
  // waited for the report stands down, so the last call always wins.
  var latestCall = 0;
  return () async {
    final call = ++latestCall;
    try {
      final scheduler = ref.read(sleepOutlookNotificationSchedulerProvider);
      bool enabledNow() =>
          ref.read(notificationSettingsProvider).sleepOutlookEnabled;
      final now = ref.read(clockProvider).now();
      final day = ref.read(sleepDayProvider);
      final today = sleepIntelligenceProvider(dateIso(day.date));

      SleepIntelligenceReport? report;
      if (enabledNow()) {
        // A report built before the outlook exists (it starts at 15:00) is
        // kept by the provider; read it again once the evening has come.
        if (day.isEvening &&
            ref.exists(today) &&
            ref.read(today).hasValue &&
            ref.read(today).requireValue.outlook == null) {
          ref.invalidate(today);
        }
        try {
          report = await ref.read(today.future).timeout(_reportTimeout);
        } catch (_) {
          // No report: the alert still goes out, with the generic text.
        }
      }
      // The switch may have been turned off while the report was building.
      if (call != latestCall) return;
      final enabled = enabledNow();
      await scheduler.reschedule(
        enabled: enabled,
        outlook: enabled ? report?.outlook : null,
        usualBedtime: !enabled || report == null
            ? null
            : usualBedtimeTonight(report.rhythm, day.date),
        now: now,
        use24h: ref.read(use24HourClockProvider),
      );
    } catch (_) {
      // Best effort, like the other schedulers.
    }
  };
});
