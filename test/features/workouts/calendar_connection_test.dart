import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/workouts/application/calendar_providers.dart';
import 'package:herculex/features/workouts/data/google_calendar_backend.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

Future<ProviderContainer> _container(
  Map<String, Object> prefs, {
  PlatformCapabilities caps = const PlatformCapabilities(
    isWeb: false,
    platform: TargetPlatform.android,
  ),
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final db = await openTestDatabase();
  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      sharedPreferencesProvider.overrideWithValue(
        await SharedPreferences.getInstance(),
      ),
      platformCapabilitiesProvider.overrideWithValue(caps),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await db.close();
  });
  return container;
}

void main() {
  test('an install that had device sync on keeps it', () async {
    final c = await _container({'herculex_calendar_sync_enabled': true});
    expect(c.read(calendarConnectionProvider).target, CalendarTarget.device);
    expect(c.read(calendarSyncEnabledProvider), isTrue);
  });

  test('a fresh install starts disconnected', () async {
    final c = await _container({});
    expect(c.read(calendarSyncEnabledProvider), isFalse);
    expect(c.read(selectedCalendarIdProvider), isNull);
  });

  test('connecting Google switches the sync over and is remembered', () async {
    final c = await _container({
      'herculex_calendar_sync_enabled': true,
      'herculex_calendar_id': 'device-cal',
    });
    await c
        .read(calendarConnectionProvider.notifier)
        .useGoogle(calendarId: 'g@group', account: 'me@example.com');

    expect(c.read(selectedCalendarIdProvider), 'g@group');
    expect(
      c.read(calendarServiceProvider).backend,
      isA<GoogleCalendarBackend>(),
    );

    final prefs = c.read(sharedPreferencesProvider);
    final reloaded = CalendarConnectionNotifier(prefs).state;
    expect(reloaded.target, CalendarTarget.google);
    expect(reloaded.googleAccount, 'me@example.com');
  });

  test('disconnecting stays disconnected, even with the old switch', () async {
    final c = await _container({'herculex_calendar_sync_enabled': true});
    await c.read(calendarConnectionProvider.notifier).disconnect();

    final prefs = c.read(sharedPreferencesProvider);
    expect(CalendarConnectionNotifier(prefs).state.isConnected, isFalse);
  });

  test('the web never syncs a calendar', () async {
    final c = await _container({
      'herculex_calendar_target': 'google',
    }, caps: const PlatformCapabilities.web());
    expect(c.read(calendarSyncEnabledProvider), isFalse);
  });
}
