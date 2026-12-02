import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/workouts/data/device_calendar_backend.dart';
import 'package:herculex/features/workouts/data/google_calendar_auth.dart';
import 'package:herculex/features/workouts/data/google_calendar_backend.dart';
import 'package:herculex/features/workouts/domain/calendar_backend.dart';
import 'package:herculex/features/workouts/domain/calendar_service.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

/// Before Google Calendar existed this switched the device-calendar sync.
const _kLegacySyncEnabledKey = 'herculex_calendar_sync_enabled';
const _kTargetKey = 'herculex_calendar_target';
const _kDeviceCalendarIdKey = 'herculex_calendar_id';
const _kGoogleCalendarIdKey = 'herculex_google_calendar_id';
const _kGoogleAccountKey = 'herculex_google_calendar_account';
const _kCalendarLastSyncKey = 'herculex_calendar_last_sync_timestamp';

/// Which calendar the schedule syncs with.
enum CalendarTarget { none, google, device }

@immutable
class CalendarConnection {
  const CalendarConnection({
    this.target = CalendarTarget.none,
    this.googleAccount,
    this.googleCalendarId,
    this.deviceCalendarId,
  });

  final CalendarTarget target;

  /// The Google account's email, for display.
  final String? googleAccount;
  final String? googleCalendarId;

  /// The device calendar the user picked; null means "Herculex Training".
  final String? deviceCalendarId;

  bool get isConnected => target != CalendarTarget.none;

  /// The calendar the sync writes to; null lets the backend pick its
  /// "Herculex Training" calendar.
  String? get calendarId => switch (target) {
    CalendarTarget.google => googleCalendarId,
    CalendarTarget.device => deviceCalendarId,
    CalendarTarget.none => null,
  };
}

/// The user's calendar choice. Always disconnected where there is no phone
/// calendar or Google sign-in (the web), so nothing reaches those plugins.
final calendarConnectionProvider =
    StateNotifierProvider<CalendarConnectionNotifier, CalendarConnection>((
      ref,
    ) {
      return CalendarConnectionNotifier(
        ref.watch(sharedPreferencesProvider),
        supported: ref.watch(platformCapabilitiesProvider).hasDeviceCalendar,
      );
    });

class CalendarConnectionNotifier extends StateNotifier<CalendarConnection> {
  CalendarConnectionNotifier(this._prefs, {bool supported = true})
    : super(supported ? _read(_prefs) : const CalendarConnection());

  final SharedPreferences _prefs;

  static CalendarConnection _read(SharedPreferences prefs) {
    final target = switch (prefs.getString(_kTargetKey)) {
      'google' => CalendarTarget.google,
      'device' => CalendarTarget.device,
      'none' => CalendarTarget.none,
      // Installs from before the choice existed: the old switch decides.
      _ =>
        (prefs.getBool(_kLegacySyncEnabledKey) ?? false)
            ? CalendarTarget.device
            : CalendarTarget.none,
    };
    return CalendarConnection(
      target: target,
      googleAccount: prefs.getString(_kGoogleAccountKey),
      googleCalendarId: prefs.getString(_kGoogleCalendarIdKey),
      deviceCalendarId: prefs.getString(_kDeviceCalendarIdKey),
    );
  }

  Future<void> useGoogle({required String calendarId, String? account}) async {
    await _prefs.setString(_kTargetKey, 'google');
    await _prefs.setString(_kGoogleCalendarIdKey, calendarId);
    if (account != null) await _prefs.setString(_kGoogleAccountKey, account);
    state = _read(_prefs);
  }

  Future<void> useDevice() async {
    await _prefs.setString(_kTargetKey, 'device');
    state = _read(_prefs);
  }

  Future<void> setDeviceCalendarId(String? id) async {
    if (id == null) {
      await _prefs.remove(_kDeviceCalendarIdKey);
    } else {
      await _prefs.setString(_kDeviceCalendarIdKey, id);
    }
    state = _read(_prefs);
  }

  Future<void> disconnect() async {
    await _prefs.setString(_kTargetKey, 'none');
    await _prefs.setBool(_kLegacySyncEnabledKey, false);
    await _prefs.remove(_kGoogleAccountKey);
    state = _read(_prefs);
  }
}

/// Whether any calendar sync is on.
final calendarSyncEnabledProvider = Provider<bool>(
  (ref) => ref.watch(calendarConnectionProvider).isConnected,
);

/// The calendar the sync writes to (null = "Herculex Training").
final selectedCalendarIdProvider = Provider<String?>(
  (ref) => ref.watch(calendarConnectionProvider).calendarId,
);

final googleCalendarAuthProvider = Provider<GoogleSignInCalendarAuth>(
  (ref) => GoogleSignInCalendarAuth(
    isConfigured: GoogleSignInCalendarAuth.isConfiguredFor(
      ref.watch(platformCapabilitiesProvider),
    ),
  ),
);

final googleCalendarBackendProvider = Provider<GoogleCalendarBackend>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return GoogleCalendarBackend(
    ref.watch(googleCalendarAuthProvider),
    client: client,
    timeZone: _localTimeZone,
  );
});

final deviceCalendarBackendProvider = Provider<DeviceCalendarBackend>(
  (ref) => DeviceCalendarBackend(),
);

/// The device's IANA zone once `CalendarService` has set it up.
String? _localTimeZone() {
  try {
    final name = tz.local.name;
    return name == 'UTC' ? null : name;
  } catch (_) {
    return null;
  }
}

/// The sync, talking to whichever calendar the user connected.
final calendarServiceProvider = Provider<CalendarService>((ref) {
  final target = ref.watch(calendarConnectionProvider.select((c) => c.target));
  final CalendarBackend backend = target == CalendarTarget.google
      ? ref.watch(googleCalendarBackendProvider)
      : ref.watch(deviceCalendarBackendProvider);
  return CalendarService(ref.watch(appDatabaseProvider), backend: backend);
});

/// Last timestamp when calendar sync completed.
final lastCalendarSyncTimestampProvider =
    StateNotifierProvider<LastCalendarSyncNotifier, DateTime?>((ref) {
      final prefs = ref.watch(sharedPreferencesProvider);
      return LastCalendarSyncNotifier(prefs);
    });

class LastCalendarSyncNotifier extends StateNotifier<DateTime?> {
  final SharedPreferences _prefs;
  LastCalendarSyncNotifier(this._prefs)
    : super(
        _prefs.getInt(_kCalendarLastSyncKey) != null
            ? DateTime.fromMillisecondsSinceEpoch(
                _prefs.getInt(_kCalendarLastSyncKey)!,
              )
            : null,
      );

  Future<void> recordSync() async {
    final now = DateTime.now();
    state = now;
    await _prefs.setInt(_kCalendarLastSyncKey, now.millisecondsSinceEpoch);
  }
}

/// Writable calendars on the device, for the device-calendar picker.
final availableCalendarsProvider = FutureProvider<List<CalendarInfo>>((
  ref,
) async {
  return ref.watch(deviceCalendarBackendProvider).writableCalendars();
});

/// State of 2-way sync action (idle, syncing, success, error)
enum CalendarSyncStateStatus { idle, syncing, success, error }

class CalendarSyncState {
  final CalendarSyncStateStatus status;
  final CalendarSyncResult? result;
  final String? error;

  const CalendarSyncState({
    this.status = CalendarSyncStateStatus.idle,
    this.result,
    this.error,
  });

  bool get isSyncing => status == CalendarSyncStateStatus.syncing;
}

final calendarSyncControllerProvider =
    StateNotifierProvider<CalendarSyncController, CalendarSyncState>((ref) {
      final service = ref.watch(calendarServiceProvider);
      final calendarId = ref.watch(selectedCalendarIdProvider);
      return CalendarSyncController(ref, service, calendarId);
    });

class CalendarSyncController extends StateNotifier<CalendarSyncState> {
  final Ref _ref;
  final CalendarService _service;
  final String? _calendarId;

  CalendarSyncController(this._ref, this._service, this._calendarId)
    : super(const CalendarSyncState());

  /// A sync the user asked for, so it may ask for calendar access.
  Future<CalendarSyncResult> syncNow() async {
    state = const CalendarSyncState(status: CalendarSyncStateStatus.syncing);
    final result = await _service.syncTwoWay(
      calendarId: _calendarId,
      interactive: true,
    );
    if (!mounted) return result;

    if (result.success) {
      await _ref.read(lastCalendarSyncTimestampProvider.notifier).recordSync();
      state = CalendarSyncState(
        status: CalendarSyncStateStatus.success,
        result: result,
      );
    } else {
      state = CalendarSyncState(
        status: CalendarSyncStateStatus.error,
        result: result,
        error: result.error ?? 'Failed to sync calendar',
      );
    }
    return result;
  }
}

/// Connecting and disconnecting calendars.
final calendarSetupProvider = Provider<CalendarSetup>(CalendarSetup.new);

class CalendarSetup {
  CalendarSetup(this._ref);

  final Ref _ref;

  /// Google sign-in with the calendar scopes, then the "Herculex Training"
  /// calendar is found or created, the sync switches to it and runs once.
  /// Null when the user backed out of Google's screens.
  Future<CalendarSyncResult?> connectGoogle() async {
    final backend = _ref.read(googleCalendarBackendProvider);
    if (!await backend.authorize()) return null;
    final calendarId = await backend.resolveDefaultCalendar();
    await _ref
        .read(calendarConnectionProvider.notifier)
        .useGoogle(
          calendarId: calendarId,
          account: _ref.read(googleCalendarAuthProvider).email,
        );
    return _ref.read(calendarSyncControllerProvider.notifier).syncNow();
  }

  /// The phone's own calendar instead. Null when access was refused.
  Future<CalendarSyncResult?> connectDevice() async {
    if (!await _ref.read(deviceCalendarBackendProvider).authorize()) {
      return null;
    }
    await _ref.read(calendarConnectionProvider.notifier).useDevice();
    return _ref.read(calendarSyncControllerProvider.notifier).syncNow();
  }

  /// Stops syncing. Events already in the calendar stay; for Google the
  /// app's access is withdrawn too.
  Future<void> disconnect() async {
    final wasGoogle =
        _ref.read(calendarConnectionProvider).target == CalendarTarget.google;
    await _ref.read(calendarConnectionProvider.notifier).disconnect();
    if (wasGoogle) await _ref.read(googleCalendarAuthProvider).disconnect();
  }
}
