import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// Loads the zone database if needed and points `tz.local` at the device's
/// zone. The one place that does this, for the main isolate and for the
/// notification background isolate alike.
///
/// `tz.initializeTimeZones()` on its own is a trap: it *resets* `tz.local`
/// to UTC. A background notification handler that called just that (and
/// then rescheduled supplement reminders with `TZDateTime(tz.local, …)`)
/// moved an 08:00 daily reminder to 08:00 UTC — 09:00 or 10:00 in Slovenia —
/// until the app was next opened. In the main isolate the same call would
/// shift every notification the app schedules afterwards.
///
/// The device zone is read every time: it changes when the user travels.
/// Best-effort: if the zone cannot be resolved, `tz.local` stays as it was
/// (UTC on a fresh isolate) rather than throwing.
Future<void> ensureLocalTimezone() async {
  if (!tz.timeZoneDatabase.isInitialized) tz.initializeTimeZones();
  try {
    final deviceTz = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(deviceTz.identifier));
  } catch (_) {}
}
