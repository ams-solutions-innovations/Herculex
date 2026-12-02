import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/sync_service.dart';

import 'fake_sync_backend_service.dart';

/// A first pull can take minutes on a bad connection. If the person signs out
/// and a different account signs in meanwhile, the answer that finally arrives
/// belongs to the previous account and must not land in the wiped phone, with
/// its cursors, ahead of the new account's own pull.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late FakeSyncBackendService backend;
  late SyncService sync;
  late Completer<void> gate;

  Map<String, dynamic> gym(String user) => {
    'id': 'gym-of-$user',
    'user_id': user,
    'name': 'Gym of $user',
    'is_default': 0,
    'created_at': DateTime.now().toIso8601String(),
    'updated_at': DateTime.now().toIso8601String(),
    'deleted_at': null,
  };

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    backend = FakeSyncBackendService()
      ..seedRemoteRow('gyms', gym('user-a'))
      ..seedRemoteRow('gyms', gym('user-b'));
    gate = Completer<void>();
    sync = SyncService(db: db, backend: backend);
  });

  tearDown(() async {
    if (!gate.isCompleted) gate.complete();
    await sync.dispose();
    backend.close();
    await db.close();
  });

  test('control: with no switch the slow answer does land', () async {
    backend.pullGate = gate.future;
    final starting = sync.start('user-a');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    gate.complete();
    await starting;

    expect(
      (await db.select(db.gyms).get()).map((g) => g.name),
      contains('Gym of user-a'),
    );
  });

  test('an answer for the previous account is dropped', () async {
    backend.pullGate = gate.future;
    unawaited(sync.start('user-a')); // its first pull is held open
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final stopping = sync.stop();
    gate.complete(); // the slow answer finally arrives
    await stopping;
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(await db.select(db.gyms).get(), isEmpty);
    expect(await sync.firstPullCompleted(), isFalse);
  });

  test(
    'stop() waits for the cycle in flight, so a wipe cannot be raced',
    () async {
      backend.pullGate = gate.future;
      unawaited(sync.start('user-a'));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      var stopped = false;
      final stopping = sync.stop().then((_) => stopped = true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(stopped, isFalse, reason: 'the pull is still held open');

      gate.complete();
      await stopping;
      expect(stopped, isTrue);
    },
  );
}
