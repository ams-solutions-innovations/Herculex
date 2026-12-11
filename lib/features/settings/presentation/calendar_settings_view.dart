import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/settings/presentation/sheets/device_calendar_picker_sheet.dart';
import 'package:herculex/features/settings/presentation/widgets/calendar_duplicates_review.dart';
import 'package:herculex/features/settings/presentation/widgets/calendar_provider_card.dart';
import 'package:herculex/features/workouts/application/calendar_providers.dart';
import 'package:herculex/features/workouts/domain/calendar_backend.dart';
import 'package:herculex/features/workouts/domain/calendar_service.dart';
import 'package:intl/intl.dart';

/// Settings → Calendar sync: connect Google Calendar (or, instead, a
/// calendar on the phone) for two-way sync of the training schedule.
class CalendarSettingsView extends ConsumerStatefulWidget {
  const CalendarSettingsView({super.key});

  @override
  ConsumerState<CalendarSettingsView> createState() =>
      _CalendarSettingsViewState();
}

enum _Action { google, device, disconnect }

class _CalendarSettingsViewState extends ConsumerState<CalendarSettingsView> {
  /// What is being connected or disconnected; every button waits for it.
  _Action? _running;

  Future<void> _guard(_Action action, Future<void> Function() run) async {
    if (_running != null) return;
    setState(() => _running = action);
    try {
      await run();
    } finally {
      if (mounted) setState(() => _running = null);
    }
  }

  Future<void> _connectGoogle() => _guard(_Action.google, () async {
    final current = ref.read(calendarConnectionProvider).target;
    if (current == CalendarTarget.device &&
        !await _confirm(
          title: 'Switch to Google Calendar?',
          body:
              'Workouts stop syncing with the calendar on this phone. Events '
              'already there stay.',
          action: 'Switch',
        )) {
      return;
    }
    try {
      final result = await ref.read(calendarSetupProvider).connectGoogle();
      if (result != null) _report(result, connected: 'Google Calendar');
    } catch (e) {
      final message = _connectError(e);
      if (message != null) _notice(message, error: true);
    }
  });

  Future<void> _connectDevice() => _guard(_Action.device, () async {
    final current = ref.read(calendarConnectionProvider).target;
    if (current == CalendarTarget.google &&
        !await _confirm(
          title: "Use this phone's calendar?",
          body:
              'Workouts stop syncing with Google Calendar. Events already '
              'there stay.',
          action: 'Switch',
        )) {
      return;
    }
    final result = await ref.read(calendarSetupProvider).connectDevice();
    if (result == null) {
      _notice(
        "Calendar access was denied. Allow it in the phone's settings.",
        error: true,
      );
    } else {
      _report(result, connected: 'Calendar');
    }
  });

  Future<void> _disconnect(String name) => _guard(_Action.disconnect, () async {
    if (!await _confirm(
      title: 'Disconnect $name?',
      body: 'Workouts stop syncing. Events already in the calendar stay.',
      action: 'Disconnect',
    )) {
      return;
    }
    await ref.read(calendarSetupProvider).disconnect();
    _notice('Calendar sync turned off.');
  });

  Future<void> _syncNow() async {
    final result = await ref
        .read(calendarSyncControllerProvider.notifier)
        .syncNow();
    _report(result);
  }

  void _report(CalendarSyncResult result, {String? connected}) {
    if (!result.success) {
      _notice(
        connected == null
            ? 'Sync failed: ${result.error}'
            : '$connected connected, but the first sync failed: '
                  '${result.error}',
        error: true,
      );
      return;
    }
    final changes = result.pushedCount + result.pulledCount;
    _notice(switch (connected) {
      null when changes == 0 => 'Calendar is up to date.',
      null =>
        'Calendar synced: ${result.pushedCount} sent, '
            '${result.pulledCount} updated here.',
      _ => '$connected connected. ${_workouts(result.pushedCount)} synced.',
    });
  }

  static String _workouts(int n) => n == 1 ? '1 workout' : '$n workouts';

  /// A readable reason, or null when the user simply backed out.
  static String? _connectError(Object e) {
    if (e is PlatformException) {
      if (e.code == 'sign_in_canceled') return null;
      if (e.code == 'network_error') {
        return 'No connection to Google. Try again when you are online.';
      }
      // ApiException 10: the app's Android OAuth client (package + SHA-1)
      // is missing from the Google Cloud project.
      if ('${e.message}'.contains(': 10:')) {
        return "Google sign-in isn't set up for this build of the app yet.";
      }
      return 'Google sign-in failed (${e.code}).';
    }
    if (e is CalendarAuthException) return e.message;
    if (e is StateError) return e.message;
    return 'Could not connect Google Calendar.';
  }

  void _notice(String message, {bool error = false}) {
    if (!mounted) return;
    AppNotice.show(
      context,
      message,
      kind: error ? AppNoticeKind.error : AppNoticeKind.success,
    );
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  static String _lastSynced(BuildContext context, DateTime? at, DateTime now) {
    if (at == null) return 'Not yet';
    final sameDay =
        at.year == now.year && at.month == now.month && at.day == now.day;
    return sameDay
        ? 'Today, ${formatClockTime(context, at)}'
        : '${DateFormat('d MMM').format(at)}, ${formatClockTime(context, at)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final caps = ref.watch(platformCapabilitiesProvider);
    final googleReady = ref.watch(googleCalendarAuthProvider).isConfigured;
    final connection = ref.watch(calendarConnectionProvider);
    final sync = ref.watch(calendarSyncControllerProvider);
    final lastSync = _lastSynced(
      context,
      ref.watch(lastCalendarSyncTimestampProvider),
      ref.watch(clockProvider).now(),
    );
    final isGoogle = connection.target == CalendarTarget.google;
    final isDevice = connection.target == CalendarTarget.device;
    final needsReconnect = sync.result?.needsReconnect ?? false;
    final busy = _running != null || sync.isSyncing;

    final syncButton = FilledButton.tonalIcon(
      onPressed: busy ? null : _syncNow,
      icon: sync.isSyncing
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.sync_rounded, size: 18),
      label: Text(sync.isSyncing ? 'Syncing…' : 'Sync now'),
    );

    return HxScreenShell(
      title: 'Calendar sync',
      titleIcon: Icons.event_rounded,
      children: [
        if (caps.hasGoogleCalendar) ...[
          const HxSectionHeader('Google Calendar'),
          const SizedBox(height: 10),
          CalendarProviderCard(
            icon: Icons.event_available_rounded,
            title: 'Google Calendar',
            connected: isGoogle,
            status: isGoogle
                ? (connection.googleAccount ?? 'Connected')
                : 'Not connected',
            description: isGoogle
                ? null
                : 'Workouts go to a separate "$herculexCalendarName" '
                      'calendar in your Google account and sync both ways. '
                      "Herculex can't see your other events.",
            details: isGoogle
                ? [('Calendar', herculexCalendarName), ('Last sync', lastSync)]
                : const [],
            warning: !googleReady
                ? (caps.isIOS
                      ? "Google Calendar isn't set up on iPhone yet. Use the "
                            'calendars on this phone below.'
                      : "Google sign-in isn't set up in this build.")
                : (isGoogle && needsReconnect
                      ? 'Google Calendar needs to be connected again.'
                      : null),
            actions: [
              if (!isGoogle || needsReconnect)
                FilledButton.icon(
                  onPressed: busy || !googleReady ? null : _connectGoogle,
                  icon: _running == _Action.google
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.link_rounded, size: 18),
                  label: Text(
                    isGoogle ? 'Reconnect' : 'Connect Google Calendar',
                  ),
                ),
              if (isGoogle) ...[
                if (!needsReconnect) syncButton,
                TextButton(
                  onPressed: busy ? null : () => _disconnect('Google Calendar'),
                  child: const Text('Disconnect'),
                ),
              ],
            ],
          ),
          const SizedBox(height: HxSpace.x6),
        ],
        const HxSectionHeader('On this phone'),
        const SizedBox(height: 10),
        CalendarProviderCard(
          icon: Icons.smartphone_rounded,
          title: "This phone's calendar",
          connected: isDevice,
          status: isDevice ? 'Syncing' : 'Off',
          description: isDevice
              ? null
              : 'Samsung, iCloud or any other account on this phone — '
                    'instead of Google Calendar.',
          details: isDevice
              ? [
                  ('Calendar', _deviceCalendarName(connection)),
                  ('Last sync', lastSync),
                ]
              : const [],
          actions: [
            if (isDevice) ...[
              syncButton,
              TextButton(
                onPressed: busy
                    ? null
                    : () => showDeviceCalendarPickerSheet(context),
                child: const Text('Change calendar'),
              ),
              TextButton(
                onPressed: busy ? null : () => _disconnect('the calendar'),
                child: const Text('Turn off'),
              ),
            ] else
              OutlinedButton.icon(
                onPressed: busy ? null : _connectDevice,
                icon: const Icon(Icons.smartphone_rounded, size: 18),
                label: const Text("Use this phone's calendar"),
              ),
          ],
        ),
        if (connection.isConnected) ...[
          const SizedBox(height: HxSpace.x6),
          HxSettingsCard(
            children: [
              HxSettingsTile(
                icon: Icons.copy_all_rounded,
                label: 'Review duplicate workouts',
                subtitle: 'Events written more than once',
                chevron: true,
                onTap: busy
                    ? null
                    : () => reviewCalendarDuplicates(context, ref),
              ),
            ],
          ),
        ],
        const SizedBox(height: HxSpace.x4),
        Text(
          'Moving a workout in your calendar moves it in Herculex too, and '
          'the other way round. Skipped workouts come out of the calendar.',
          style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
        ),
      ],
    );
  }

  String _deviceCalendarName(CalendarConnection connection) {
    final id = connection.deviceCalendarId;
    if (id == null) return herculexCalendarName;
    final calendars = ref.watch(availableCalendarsProvider).valueOrNull;
    return calendars?.firstWhereOrNull((c) => c.id == id)?.name ??
        'Selected calendar';
  }
}
