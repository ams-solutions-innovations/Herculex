import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/sleep/data/sleep_repository.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late SleepRepository repo;

  setUp(() async {
    db = await openTestDatabase();
    repo = SleepRepository(db, FakeClock(DateTime(2026, 12, 9, 8)));
  });
  tearDown(() => db.close());

  Future<void> add(String dateIso, String stage, DateTime from, int minutes) =>
      db
          .into(db.sleepSegments)
          .insert(
            SleepSegmentsCompanion.insert(
              dateIso: dateIso,
              stage: stage,
              startAt: from,
              endAt: from.add(Duration(minutes: minutes)),
            ),
          );

  test("reads one night's stages in time order", () async {
    final start = DateTime(2026, 12, 8, 23);
    await add('2026-12-09', 'deep', start.add(const Duration(hours: 1)), 40);
    await add('2026-12-09', 'light', start, 60);
    await add('2026-12-09', 'unknown', start, 5);
    await add('2026-12-08', 'rem', start, 20);

    final segments = await repo.watchSegments('2026-12-09').first;

    expect(segments.map((s) => s.stage), [SleepStage.light, SleepStage.deep]);
    expect(segments.first.from, start);
  });

  test('a night without stages reads empty', () async {
    expect(await repo.watchSegments('2026-12-09').first, isEmpty);
  });

  group('recentNightSegments', () {
    test('is the newest nights first, each in time order', () async {
      final a = DateTime(2026, 12, 7, 23);
      final b = DateTime(2026, 12, 8, 23);
      await add('2026-12-08', 'light', a.add(const Duration(minutes: 20)), 60);
      await add('2026-12-08', 'awake', a, 20);
      await add('2026-12-09', 'awake', b, 10);
      await add('2026-12-09', 'light', b.add(const Duration(minutes: 10)), 60);

      final nights = await repo.recentNightSegments(14);

      expect(nights, hasLength(2));
      expect(nights.first.first.from, b);
      expect(nights.last.map((s) => s.stage), [
        SleepStage.awake,
        SleepStage.light,
      ]);
    });

    test('reads no more than the newest nights asked for', () async {
      for (var d = 5; d <= 9; d++) {
        await add('2026-12-0$d', 'light', DateTime(2026, 12, d, 23), 60);
      }
      expect(await repo.recentNightSegments(3), hasLength(3));
    });

    test('leaves out nights older than the window', () async {
      await add('2026-11-01', 'light', DateTime(2026, 11, 1, 23), 60);
      await add('2026-12-08', 'light', DateTime(2026, 12, 8, 23), 60);
      expect(await repo.recentNightSegments(14), hasLength(1));
    });

    test('drops a stage it does not know', () async {
      await add('2026-12-08', 'unknown', DateTime(2026, 12, 8, 23), 60);
      expect(await repo.recentNightSegments(14), isEmpty);
    });
  });
}
