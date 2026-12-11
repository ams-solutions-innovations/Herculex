// A `DateTimeColumn` that is missing from its table's `dateTimeColumns` is
// pushed to Postgres as a raw epoch integer, which `timestamptz` rejects, so
// the outbox retries and then quarantines the whole row. Nothing else fails,
// so this test lists every such column.
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/data/sync/sync_table_specs.dart';

import '../support/test_database.dart';
import 'fake_sync_backend_service.dart';

/// Columns `SyncService` handles on every table, so specs never repeat them.
const _universal = {'deleted_at', 'updated_at', 'synced_at'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'every DateTimeColumn of a synced table is converted on push and pull',
    () async {
      final db = await openTestDatabase();
      addTearDown(db.close);

      final missing = <String>[];
      for (final table in db.allTables) {
        final spec = syncTableSpecsByName[table.actualTableName];
        if (spec == null) {
          continue;
        }
        for (final column in table.$columns) {
          final isDateTime = column.type == DriftSqlType.dateTime;
          if (!isDateTime ||
              _universal.contains(column.name) ||
              spec.localOnlyColumns.contains(column.name) ||
              spec.dateTimeColumns.contains(column.name)) {
            continue;
          }
          missing.add('${table.actualTableName}.${column.name}');
        }
      }

      expect(
        missing,
        isEmpty,
        reason: 'add these to dateTimeColumns in sync_table_specs.dart',
      );
    },
  );

  test('the meal and weigh-in times are converted', () {
    expect(
      syncTableSpecsByName['food_entries']!.dateTimeColumns,
      contains('eaten_at'),
    );
    expect(
      syncTableSpecsByName['body_measurements']!.dateTimeColumns,
      contains('measured_at'),
    );
  });

  group('a push', () {
    late AppDatabase db;
    late FakeSyncBackendService backend;
    late SyncService sync;

    setUp(() async {
      db = await openTestDatabase();
      backend = FakeSyncBackendService();
      sync = SyncService(db: db, backend: backend);
      await sync.start('user-1');
    });

    tearDown(() async {
      await sync.dispose();
      backend.close();
      await db.close();
    });

    Map<String, dynamic> pushed(String table) =>
        backend.upsertCalls.lastWhere((c) => c.$1 == table).$2;

    test('sends a meal time as an ISO timestamp, and none as null', () async {
      final eatenAt = DateTime.utc(2026, 12, 8, 19, 30);
      await db
          .into(db.foodEntries)
          .insert(
            FoodEntriesCompanion.insert(
              dateIso: '2026-12-08',
              meal: 'dinner',
              eatenAt: Value(eatenAt),
            ),
          );
      await sync.pushOnce();
      expect(
        DateTime.parse(pushed('food_entries')['eaten_at'] as String),
        eatenAt,
      );

      await db
          .into(db.foodEntries)
          .insert(
            FoodEntriesCompanion.insert(dateIso: '2026-12-08', meal: 'snack'),
          );
      await sync.pushOnce();
      expect(pushed('food_entries')['eaten_at'], isNull);
    });

    test('sends a weigh-in time as an ISO timestamp', () async {
      final measuredAt = DateTime.utc(2026, 12, 8, 6, 45);
      await db
          .into(db.bodyMeasurements)
          .insert(
            BodyMeasurementsCompanion.insert(
              dateIso: '2026-12-08',
              metric: 'weight',
              value: 82.4,
              measuredAt: Value(measuredAt),
            ),
          );
      await sync.pushOnce();
      expect(
        DateTime.parse(pushed('body_measurements')['measured_at'] as String),
        measuredAt,
      );
    });
  });
}
