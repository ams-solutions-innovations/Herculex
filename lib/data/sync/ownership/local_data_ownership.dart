import 'package:drift/drift.dart';
import 'package:herculex/data/local/local_data_wipe.dart';
import 'package:herculex/data/local/migrations/sync_backfill.dart'
    show isCustomFilteredTableNames;
import 'package:herculex/data/sync/preferences/synced_preferences_bridge.dart';
import 'package:herculex/data/sync/sync_table_specs.dart';
import 'package:uuid/uuid.dart';

/// Whose the data on this phone is, seen from the account signing in.
enum LocalOwnershipState {
  /// This account's already.
  thisAccount,

  /// Nobody's, and there is nothing to lose: it can be claimed.
  unclaimedEmpty,

  /// Made before anyone signed in. The person chooses: move it, or delete it.
  unclaimedData,

  /// Another account's, with nothing left of it but bookkeeping.
  otherAccountEmpty,

  /// Another account's. The person chooses: move it, or keep them apart.
  otherAccountData;

  bool get needsChoice => this == unclaimedData || this == otherAccountData;
}

/// The id a row takes when [userId] moves it into their account.
///
/// Cloud ids are unique across all accounts and a row can only be written by
/// its owner, so a moved row cannot keep its id. Derived rather than random: a
/// move that was cut off and run again arrives at the same ids.
String movedSyncUuid(String userId, String oldId) =>
    const Uuid().v5(Namespace.url.value, 'herculex:moved:$userId:$oldId');

final _uuidPattern = RegExp(
  r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
  r'[0-9a-fA-F]{12}',
);

/// [text] with every moved id in it replaced.
String rewriteMovedIds(String text, Map<String, String> movedIds) =>
    text.replaceAllMapped(_uuidPattern, (m) => movedIds[m[0]] ?? m[0]!);

/// Only the custom rows of a catalogue table are the person's.
String _ownRowsOnly(String table) =>
    isCustomFilteredTableNames.contains(table) && table != 'recipes'
    ? ' AND is_custom = 1'
    : '';

/// The one row the app makes on its own: the Archive folder of the templates
/// screen (`TemplatesRepository.ensureArchiveFolder`). With nothing filed in
/// it, it is not the person's.
const _emptyArchiveFolder =
    "lower(trim(name)) = 'archive' AND id NOT IN "
    '(SELECT folder_id FROM workout_templates WHERE folder_id IS NOT NULL)';

/// Whether any table holds something the person made or recorded.
Future<bool> hasLocalUserData(GeneratedDatabase db) async {
  for (final table in [...fullyClearedTables, ...catalogueTables]) {
    final where = catalogueTables.contains(table)
        ? ' WHERE is_custom = 1'
        : table == 'workout_folders'
        ? ' WHERE NOT ($_emptyArchiveFolder)'
        : '';
    final row = await db
        .customSelect('SELECT 1 FROM $table$where LIMIT 1')
        .getSingleOrNull();
    if (row != null) return true;
  }
  return false;
}

/// Old id to new id for every row of [db] that syncs.
Future<Map<String, String>> movedIdsFor(
  GeneratedDatabase db,
  String userId,
) async {
  final ids = <String, String>{};
  for (final table in syncTableOrder) {
    final isPreferences = table == 'user_preferences';
    final rows = await db
        .customSelect(
          'SELECT sync_uuid${isPreferences ? ', pref_key' : ''} FROM $table '
          'WHERE sync_uuid IS NOT NULL${_ownRowsOnly(table)}',
        )
        .get();
    for (final row in rows) {
      final old = row.read<String>('sync_uuid');
      ids[old] = isPreferences
          // The id every device of this account uses for the key.
          ? SyncedPreferencesBridge.syncUuidFor(
              userId,
              row.read<String>('pref_key'),
            )
          : movedSyncUuid(userId, old);
    }
  }
  return ids;
}

/// Writes [movedIds] into every row and every text column that names one.
/// Run inside a transaction: the outbox and cursors are rebuilt after it.
Future<void> applyMovedIds(
  GeneratedDatabase db,
  Map<String, String> movedIds,
) async {
  // A preference the old account deleted is its history: pushed under the new
  // account it would delete that account's value for the key.
  await db.customUpdate(
    'DELETE FROM user_preferences WHERE deleted_at IS NOT NULL',
  );
  // The account has its own, or makes one; moved, it would have two.
  await db.customUpdate(
    'DELETE FROM workout_folders WHERE $_emptyArchiveFolder',
  );
  for (final table in syncTableOrder) {
    final rows = await db
        .customSelect(
          'SELECT rowid AS r, sync_uuid FROM $table '
          'WHERE sync_uuid IS NOT NULL',
        )
        .get();
    for (final row in rows) {
      final next = movedIds[row.read<String>('sync_uuid')];
      if (next == null) continue;
      await db.customUpdate(
        // Never synced under this id: a full reconcile must not read it as
        // deleted in the cloud.
        'UPDATE $table SET sync_uuid = ?, synced_at = NULL WHERE rowid = ?',
        variables: [Variable(next), Variable(row.read<int>('r'))],
      );
    }
  }
  await _rewriteTextColumns(db, movedIds);
}

Future<void> _rewriteTextColumns(
  GeneratedDatabase db,
  Map<String, String> movedIds,
) async {
  final tables = await db
      .customSelect(
        "SELECT name, sql FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%'",
      )
      .get();
  final virtual = [
    for (final t in tables)
      if ((t.readNullable<String>('sql') ?? '').startsWith('CREATE VIRTUAL'))
        t.read<String>('name'),
  ];
  for (final t in tables) {
    final table = t.read<String>('name');
    // The outbox and cursors are cleared by the move; an index's own tables
    // are not ours to edit.
    if (table == 'pending_sync_ops' || table == 'sync_cursors') continue;
    if (virtual.any((v) => table == v || table.startsWith('${v}_'))) continue;
    final columns = await db.customSelect('PRAGMA table_info("$table")').get();
    for (final c in columns) {
      final column = c.read<String>('name');
      if (column == 'sync_uuid') continue;
      if (!c.read<String>('type').toUpperCase().contains('TEXT')) continue;
      final rows = await db
          .customSelect(
            'SELECT rowid AS r, "$column" AS v FROM "$table" '
            'WHERE "$column" LIKE \'%-____-____-____-%\'',
          )
          .get();
      for (final row in rows) {
        final value = row.read<String>('v');
        final next = rewriteMovedIds(value, movedIds);
        if (next == value) continue;
        await db.customUpdate(
          'UPDATE "$table" SET "$column" = ? WHERE rowid = ?',
          variables: [Variable(next), Variable(row.read<int>('r'))],
        );
      }
    }
  }
}

/// Queues every syncable row for upload, parents first. The `WHERE` clauses
/// mirror the trigger guards in `sync_triggers.dart`. Returns the row count.
Future<int> enqueueAllLocalData(
  GeneratedDatabase db, {
  required void Function(String message) log,
}) async {
  var enqueued = 0;
  for (final table in syncTableOrder) {
    try {
      enqueued += await db.customUpdate(
        'INSERT INTO pending_sync_ops '
        '(entity_type, entity_id, operation, created_at) '
        "SELECT ?, sync_uuid, 'upsert', strftime('%s','now') "
        'FROM $table WHERE sync_uuid IS NOT NULL${_ownRowsOnly(table)} '
        'ON CONFLICT(entity_type, entity_id) DO UPDATE SET '
        "operation = 'upsert', created_at = excluded.created_at, "
        'attempts = 0, last_error = NULL, next_retry_at = NULL',
        variables: [Variable(table)],
      );
    } on Exception catch (e) {
      // One unsyncable table must not abort the whole re-upload; the rest of
      // the database is still worth getting up.
      log('re-upload could not enqueue $table: $e');
    }
  }
  return enqueued;
}
