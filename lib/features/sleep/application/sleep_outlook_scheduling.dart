import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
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
  return () async {
    try {
      final scheduler = ref.read(sleepOutlookNotificationSchedulerProvider);
      final enabled = ref
          .read(notificationSettingsProvider)
          .sleepOutlookEnabled;
      final now = ref.read(clockProvider).now();

      SleepIntelligenceReport? report;
      if (enabled) {
        try {
          report = await ref
              .read(sleepIntelligenceProvider(dateIso(now)).future)
              .timeout(_reportTimeout);
        } catch (_) {
          // No report: the alert still goes out, with the generic text.
        }
      }
      await scheduler.reschedule(
        enabled: enabled,
        outlook: report?.outlook,
        usualBedtime: report == null
            ? null
            : usualBedtimeTonight(report.rhythm, now),
        now: now,
        use24h: ref.read(use24HourClockProvider),
      );
    } catch (_) {
      // Best effort, like the other schedulers.
    }
  };
});
