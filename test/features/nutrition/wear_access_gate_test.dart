import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';

/// The watch is part of the app: signed out, it shows none of the account's
/// data and writes none.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(WearSyncService.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> sent;

  setUp(() {
    WearSyncService.resetForTesting();
    sent = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent.add(call);
      return null;
    });
  });

  tearDown(() {
    WearSyncService.resetForTesting();
    messenger.setMockMethodCallHandler(channel, null);
  });

  Map<Object?, Object?> argumentsOf(String method) =>
      sent.singleWhere((c) => c.method == method).arguments
          as Map<Object?, Object?>;

  /// What the watch or its host sends, as the app receives it.
  Future<Object?> fromWatch(String method, [Object? arguments]) async {
    const codec = StandardMethodCodec();
    Object? answer;
    await messenger.handlePlatformMessage(
      WearSyncService.channelName,
      codec.encodeMethodCall(MethodCall(method, arguments)),
      (data) => answer = data == null ? null : codec.decodeEnvelope(data),
    );
    return answer;
  }

  test('locking overwrites every snapshot the watch holds', () async {
    await WearAccessGate.block(fastingRevision: 7);

    final quickAdd =
        jsonDecode(argumentsOf('syncQuickAddFoods')['quickadd_json'] as String)
            as Map<String, dynamic>;
    expect(quickAdd['recent'], isEmpty);
    expect(quickAdd['loggedEntries'], isEmpty);
    expect(argumentsOf('syncMacros')['calories'], 0);
    expect(argumentsOf('syncMacros')['nutrient_trends_json'], '[]');
    expect(argumentsOf('syncWorkouts')['workouts_json'], '[]');
    expect(argumentsOf('syncCatalog')['catalog_json'], '[]');
    expect(argumentsOf('syncCnsToWear')['readiness_pct'], 0);
    final fasting =
        jsonDecode(argumentsOf('syncFastingSnapshot')['fasting_json'] as String)
            as Map<String, dynamic>;
    expect(fasting['revision'], 7);
  });

  test('while locked, none of the data is sent', () async {
    await WearAccessGate.block(fastingRevision: 1);
    final watch = WearSyncService();
    sent.clear();

    await watch.syncMacros(2000, 150);
    await watch.syncCns(readinessPct: 80, status: 'Fresh');
    await watch.syncFastingSnapshot('{"revision":2}');
    await watch.syncQuickAddFoods('{"recent":[{"name":"Oats"}]}');
    await watch.syncWorkouts('[{"name":"Push day"}]');
    await watch.syncCatalog('[{"name":"Bench"}]');
    await watch.syncActiveSession('{}');
    expect(await watch.syncRestTimer('{}'), isFalse);

    expect(sent.where((c) => c.method != 'checkPendingWatchWorkout'), isEmpty);
  });

  test('while locked, what the watch sends is refused, not queued', () async {
    var logged = 0;
    var workouts = 0;
    WearSyncService();
    WearSyncService.onWatchQuickAddCommand = (_) => logged++;
    WearSyncService.onAppleWatchWorkoutEvent = (_) async {
      workouts++;
      return true;
    };
    await WearAccessGate.block(fastingRevision: 1);

    await fromWatch('onWatchQuickAddCommand', {'command_json': '{}'});
    final taken = await fromWatch('onAppleWatchWorkoutEvent', {'a': 1});
    WearAccessGate.unblock();

    // The watch keeps its copy and sends it again: nothing waits in Dart.
    expect(taken, isFalse);
    expect(logged, 0);
    expect(workouts, 0);
  });

  test('unlocking opens the watch again, once', () async {
    await WearAccessGate.block(fastingRevision: 1);
    sent.clear();

    expect(WearAccessGate.unblock(), isTrue);
    expect(WearAccessGate.unblock(), isFalse);
    await WearSyncService().syncMacros(500, 40);

    expect(argumentsOf('syncMacros')['calories'], 500);
    // Asks the host again for anything it kept while the app was locked.
    expect(sent.map((c) => c.method), contains('checkPendingWatchWorkout'));
  });
}
