import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/fasting/data/fasting_notification_scheduler.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

class _Reminders implements FastingNotificationScheduler {
  int cancelled = 0;

  @override
  Future<void> cancelFastingGoal() async => cancelled++;

  @override
  Future<void> scheduleFastingGoal(
    DateTime targetTime, {
    String planName = 'Fasting',
    bool enabled = true,
  }) async {}
}

/// What the watch's fasting buttons do to the phone's fasts.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(WearSyncService.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late AppDatabase db;
  late ProviderContainer container;
  late _Reminders reminders;
  late List<MethodCall> sent;
  final started = DateTime(2026, 12, 28, 6);

  setUp(() async {
    WearSyncService.resetForTesting();
    sent = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent.add(call);
      return null;
    });
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    reminders = _Reminders();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        fastingNotificationSchedulerProvider.overrideWithValue(reminders),
      ],
    );
    // Creating the service hooks the channel up, as the app does at start.
    container.read(wearSyncServiceProvider);
    container.listen(wearSyncControllerProvider, (_, _) {});
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    messenger.setMockMethodCallHandler(channel, null);
    WearSyncService.resetForTesting();
  });

  /// Delivers a command as the watch does and waits until the phone answers.
  Future<void> command(String action, {DateTime? from, DateTime? to}) async {
    final id = 'command-$action';
    await messenger.handlePlatformMessage(
      WearSyncService.channelName,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('onWatchFastingCommand', {
          'command_json': jsonEncode({
            'commandId': id,
            'action': action,
            'targetSeconds': 57600,
            'completed': action == 'stop',
            if (from != null) 'startedAtEpochMs': from.millisecondsSinceEpoch,
            if (to != null) 'endedAtEpochMs': to.millisecondsSinceEpoch,
          }),
        }),
      ),
      (_) {},
    );
    for (var i = 0; i < 200; i++) {
      final answered = sent.any(
        (call) =>
            call.method == 'markWatchFastingCommandApplied' &&
            (call.arguments as Map)['command_id'] == id,
      );
      if (answered) break;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    // The snapshot the watch gets back follows the answer.
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }

  Future<void> startFast() async => container
      .read(fastingRepositoryProvider)
      .startSession(57600, customStartTime: started);

  Future<List<FastingSessionData>> allFasts() =>
      db.select(db.fastingSessions).get();

  test('End fast on the watch saves the running fast', () async {
    await startFast();
    await command(
      'stop',
      from: started,
      to: started.add(const Duration(hours: 15)),
    );

    final fasts = await allFasts();
    expect(fasts, hasLength(1));
    expect(fasts.single.endedAt, started.add(const Duration(hours: 15)));
  });

  test('Discard removes the running fast and saves nothing', () async {
    await startFast();
    // The watch keeps milliseconds, the database whole seconds.
    await command(
      'discard',
      from: started.add(const Duration(milliseconds: 640)),
    );

    expect(await allFasts(), isEmpty);
    expect(reminders.cancelled, 1);
    final snapshot = sent.lastWhere(
      (call) => call.method == 'syncFastingSnapshot',
    );
    final json =
        jsonDecode((snapshot.arguments as Map)['fasting_json'] as String)
            as Map<String, dynamic>;
    final payload = json['payload'] as Map<String, dynamic>;
    expect(payload['hasActiveFast'], false);
    expect(payload['lastFastDurationSeconds'], isNull);
  });

  test('Discard leaves a fast it was not about', () async {
    await startFast();
    await command('discard', from: started.subtract(const Duration(hours: 20)));

    final fasts = await allFasts();
    expect(fasts, hasLength(1));
    expect(fasts.single.endedAt, isNull);
    expect(reminders.cancelled, 0);
  });

  test('Discard keeps a fast the phone already saved', () async {
    await startFast();
    await container
        .read(fastingRepositoryProvider)
        .endSession(endedAt: started.add(const Duration(hours: 12)));
    await command('discard', from: started);

    expect(await allFasts(), hasLength(1));
  });

  test('a late End fast adds no second copy of a saved fast', () async {
    await startFast();
    await container
        .read(fastingRepositoryProvider)
        .endSession(endedAt: started.add(const Duration(hours: 12)));
    await command(
      'stop',
      from: started,
      to: started.add(const Duration(hours: 13)),
    );

    final fasts = await allFasts();
    expect(fasts, hasLength(1));
    expect(fasts.single.endedAt, started.add(const Duration(hours: 12)));
  });

  test('a late End fast never ends a different fast', () async {
    final newer = started.add(const Duration(hours: 20));
    await container
        .read(fastingRepositoryProvider)
        .startSession(57600, customStartTime: newer);
    await command(
      'stop',
      from: started,
      to: started.add(const Duration(hours: 15)),
    );

    final fasts = await allFasts()
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    // The fast the phone never heard of is saved; the newer one keeps running.
    expect(fasts.map((f) => f.startedAt), [started, newer]);
    expect(fasts.last.endedAt, isNull);
    expect(reminders.cancelled, 0);
  });

  test('a late End fast does not bring back a discarded fast', () async {
    await startFast();
    final repo = container.read(fastingRepositoryProvider);
    await repo.deleteSession((await repo.activeSession())!.id);
    await command(
      'stop',
      from: started.add(const Duration(milliseconds: 640)),
      to: started.add(const Duration(hours: 15)),
    );

    expect(await allFasts(), isEmpty);
  });

  test('an End fast overlapping the running one adds no copy', () async {
    await startFast();
    await command(
      'stop',
      from: started.add(const Duration(minutes: 30)),
      to: started.add(const Duration(hours: 15)),
    );

    final fasts = await allFasts();
    expect(fasts, hasLength(1));
    expect(fasts.single.endedAt, isNull);
  });

  test('a late Start fast leaves a newer fast running', () async {
    final newer = started.add(const Duration(hours: 20));
    await container
        .read(fastingRepositoryProvider)
        .startSession(57600, customStartTime: newer);
    await command('start', from: started);

    final fasts = await allFasts();
    expect(fasts, hasLength(1));
    expect(fasts.single.startedAt, newer);
    expect(fasts.single.endedAt, isNull);
  });

  test('Start fast ends an older running fast as before', () async {
    await startFast();
    await command('start', from: started.add(const Duration(hours: 20)));

    final fasts = await allFasts()
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    expect(fasts, hasLength(2));
    expect(fasts.first.endedAt, isNotNull);
    expect(fasts.last.endedAt, isNull);
  });
}
