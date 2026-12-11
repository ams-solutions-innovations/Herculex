import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/sleep/data/sleep_repository.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

import '../../support/test_database.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.fixed);
  final DateTime fixed;

  @override
  DateTime now() => fixed;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a hand-entered night is marked manual, a synced one is not', () async {
    final db = await openTestDatabase();
    addTearDown(db.close);
    final repo = SleepRepository(db, _FixedClock(DateTime(2026, 12, 8, 9)));

    await repo.saveManualSleep(dateIso: '2026-12-07', totalHours: 6.5);
    await db
        .into(db.healthSamples)
        .insert(
          HealthSamplesCompanion.insert(
            dateIso: '2026-12-08',
            kind: 'sleep_hours',
            value: 7.25,
          ),
        );

    expect((await repo.getSleepForDate('2026-12-07'))!.isManual, isTrue);
    expect((await repo.getSleepForDate('2026-12-08'))!.isManual, isFalse);
  });

  test('isManual takes part in equality and copyWith', () {
    const a = SleepRecord(dateIso: '2026-12-08', totalHours: 7);
    expect(a.isManual, isFalse);
    expect(a.copyWith(isManual: true).isManual, isTrue);
    expect(a == a.copyWith(isManual: true), isFalse);
    expect(a.copyWith(isManual: true).copyWith().isManual, isTrue);
  });
}
