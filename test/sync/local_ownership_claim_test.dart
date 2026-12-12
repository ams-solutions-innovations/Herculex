import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/sync_service.dart';

import 'fake_sync_backend_service.dart';

/// Who owns this phone's data, and what happens when a different account
/// signs in. The claim is public so the session coordinator can run it (and
/// the wipe it triggers) *before* anything else reacts to the new session.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late FakeSyncBackendService backend;
  late int wipes;
  late SyncService sync;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    backend = FakeSyncBackendService();
    wipes = 0;
    sync = SyncService(
      db: db,
      backend: backend,
      // The real one is LocalAccountWiper (database + preferences).
      wipeLocalUserData: () async {
        wipes++;
        await db.customUpdate('DELETE FROM sync_cursors');
      },
    );
  });

  tearDown(() async {
    await sync.dispose();
    backend.close();
    await db.close();
  });

  test('first sign-in adopts what was made before signing in', () async {
    expect(await sync.claimLocalDatabaseFor('a'), LocalOwnership.adopted);
    expect(wipes, 0);
  });

  test('the same account again keeps its data', () async {
    await sync.claimLocalDatabaseFor('a');

    expect(await sync.claimLocalDatabaseFor('a'), LocalOwnership.owned);
    expect(wipes, 0);
  });

  test('a different account wipes through the injected routine', () async {
    await sync.claimLocalDatabaseFor('a');

    expect(await sync.claimLocalDatabaseFor('b'), LocalOwnership.switched);
    expect(wipes, 1);
  });

  test('the new owner is recorded, so a repeat is not a second wipe', () async {
    await sync.claimLocalDatabaseFor('a');
    await sync.claimLocalDatabaseFor('b');

    expect(await sync.claimLocalDatabaseFor('b'), LocalOwnership.owned);
    expect(wipes, 1);
  });

  test('start() after the claim does not wipe again', () async {
    await sync.claimLocalDatabaseFor('a');
    await sync.claimLocalDatabaseFor('b');

    await sync.start('b');

    expect(wipes, 1);
  });

  test(
    'start() claims an unowned phone, so what it syncs is recorded',
    () async {
      await sync.start('a');

      expect(await sync.claimLocalDatabaseFor('a'), LocalOwnership.owned);
    },
  );

  test('start() never wipes: taking over is the caller’s decision', () async {
    await sync.claimLocalDatabaseFor('a');

    await sync.start('b');

    expect(wipes, 0);
  });

  test('the first pull is not complete until a pull finishes', () async {
    await sync.claimLocalDatabaseFor('a');
    expect(await sync.firstPullCompleted(), isFalse);

    await sync.start('a');

    expect(await sync.firstPullCompleted(), isTrue);
  });

  test('a switch starts the first pull over', () async {
    await sync.start('a');
    expect(await sync.firstPullCompleted(), isTrue);
    await sync.stop();

    backend.failPulls = true;
    await sync.claimLocalDatabaseFor('b');

    expect(await sync.firstPullCompleted(), isFalse);
  });
}
