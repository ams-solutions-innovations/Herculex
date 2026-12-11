// nightly_biometrics is device-only: overnight vitals never leave the phone.
//
// Same checks as `test/buddy/buddy_local_only_test.dart`: the outbox
// triggers are installed from a name list at runtime, not from the table
// declarations, so this queries `sqlite_master` on a fully migrated database
// and separately checks both sync source lists.
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/migrations/sync_backfill.dart';
import 'package:herculex/data/sync/sync_table_specs.dart';

import '../../support/test_database.dart';

const _table = 'nightly_biometrics';

void main() {
  group('nightly_biometrics is local-only', () {
    test('no outbox trigger exists on it', () async {
      final db = await openTestDatabase();
      addTearDown(db.close);

      final rows = await db
          .customSelect(
            "SELECT name, tbl_name FROM sqlite_master WHERE type = 'trigger'",
          )
          .get();

      // The outbox triggers really are installed, or the check is empty.
      expect(rows, isNotEmpty);
      for (final row in rows) {
        expect(
          row.read<String>('tbl_name'),
          isNot(_table),
          reason:
              'trigger ${row.read<String>('name')} would push overnight '
              'vitals into the sync outbox',
        );
      }
    });

    test('it appears in neither sync list', () {
      expect(syncedTableNames, isNot(contains(_table)));
      expect(syncTableOrder, isNot(contains(_table)));
      expect(syncTableSpecsByName.keys, isNot(contains(_table)));
    });

    test('it has none of the sync columns', () async {
      final db = await openTestDatabase();
      addTearDown(db.close);

      final columns = await db
          .customSelect('PRAGMA table_info($_table)')
          .get();
      final names = columns.map((r) => r.read<String>('name')).toSet();

      expect(names, contains('date_iso'), reason: 'the table is there');
      for (final forbidden in const ['sync_uuid', 'updated_at', 'deleted_at']) {
        expect(names, isNot(contains(forbidden)));
      }
    });
  });
}
