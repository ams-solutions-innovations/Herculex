import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workout_import/domain/hevy_csv.dart';

const _header =
    '"title","start_time","end_time","description","exercise_title",'
    '"superset_id","exercise_notes","set_index","set_type","weight_kg",'
    '"reps","distance_km","duration_seconds","rpe"';

String _csv(List<String> rows) => [_header, ...rows].join('\n');

void main() {
  group('parseHevyCsv', () {
    test('groups rows into workouts, exercise blocks and sets', () {
      final workouts = parseHevyCsv(
        _csv([
          '"Push","Nov 2, 2026, 6:32 PM","Nov 2, 2026, 7:24 PM","Good day",'
              '"Bench Press (Barbell)",,"",0,"warmup",20,8,,,',
          '"Push","Nov 2, 2026, 6:32 PM","Nov 2, 2026, 7:24 PM","Good day",'
              '"Bench Press (Barbell)",,"",1,"normal",80,5,,0,8.5',
          '"Push","Nov 2, 2026, 6:32 PM","Nov 2, 2026, 7:24 PM","Good day",'
              '"Pull Up",,"",0,"normal",,10,,,',
          '"Legs","Jan 14, 2025, 6:00 AM","Jan 14, 2025, 7:38 AM","",'
              '"Squat (Barbell)",,"",0,"dropset",100,5,,,',
        ]),
      );

      expect(workouts, hasLength(2));
      final legs = workouts.first;
      expect(legs.title, 'Legs');
      expect(legs.startedAt, DateTime(2025, 1, 14, 6));
      expect(legs.exercises.single.sets.single.isDropSet, isTrue);

      final push = workouts.last;
      expect(push.startedAt, DateTime(2026, 11, 2, 18, 32));
      expect(push.endedAt, DateTime(2026, 11, 2, 19, 24));
      expect(push.description, 'Good day');
      expect(push.exercises.map((e) => e.title), [
        'Bench Press (Barbell)',
        'Pull Up',
      ]);
      final bench = push.exercises.first.sets;
      expect(bench.first.isWarmup, isTrue);
      expect(bench.last.weightKg, 80);
      expect(bench.last.reps, 5);
      expect(bench.last.rpe, 8.5);
      expect(bench.last.durationSeconds, isNull, reason: '0 means absent');
      expect(push.exercises.last.sets.single.weightKg, isNull);
      expect(push.setCount, 3);
    });

    test('keeps an exercise that returns later as its own block', () {
      final workouts = parseHevyCsv(
        _csv([
          '"A","Nov 2, 2026, 6:00 PM","Nov 2, 2026, 7:00 PM","","Curl",,"",0,"normal",10,10,,,',
          '"A","Nov 2, 2026, 6:00 PM","Nov 2, 2026, 7:00 PM","","Press",,"",0,"normal",20,10,,,',
          '"A","Nov 2, 2026, 6:00 PM","Nov 2, 2026, 7:00 PM","","Curl",,"",1,"normal",10,8,,,',
        ]),
      );
      expect(workouts.single.exercises.map((e) => e.title), [
        'Curl',
        'Press',
        'Curl',
      ]);
    });

    test('converts pounds and miles', () {
      final csv = [
        '"title","start_time","end_time","exercise_title","set_index",'
            '"set_type","weight_lbs","reps","distance_miles"',
        '"A","Nov 2, 2026, 6:00 PM","Nov 2, 2026, 7:00 PM","Run",0,"normal",,,1',
        '"A","Nov 2, 2026, 6:00 PM","Nov 2, 2026, 7:00 PM","Bench",0,"normal",100,5,',
      ].join('\r\n');
      final sets = [
        for (final e in parseHevyCsv(csv).single.exercises) e.sets.single,
      ];
      expect(sets.first.distanceM, closeTo(1609.344, 0.001));
      expect(sets.last.weightKg, closeTo(45.359, 0.001));
    });

    test('reads quoted commas, quotes and line breaks in notes', () {
      final workouts = parseHevyCsv(
        _csv([
          '"A","Nov 2, 2026, 6:00 PM","Nov 2, 2026, 7:00 PM",'
              '"Felt ""strong"", slept well\nsecond line","Curl",,"",0,'
              '"normal",10,10,,,',
        ]),
      );
      expect(
        workouts.single.description,
        'Felt "strong", slept well\nsecond line',
      );
    });

    test('rejects a file that is not a Hevy export', () {
      expect(
        () => parseHevyCsv('date,food,kcal\n2026-01-01,apple,52'),
        throwsA(isA<HevyCsvFormatException>()),
      );
    });

    test('treats an end time before the start as a zero-length workout', () {
      final workout = parseHevyCsv(
        _csv([
          '"A","Nov 2, 2026, 6:00 PM","Nov 2, 2026, 5:00 PM","","Curl",,"",0,"normal",10,10,,,',
        ]),
      ).single;
      expect(workout.endedAt, workout.startedAt);
    });
  });

  group('parseHevyDate', () {
    test('reads US, day-first and ISO formats', () {
      expect(
        parseHevyDate('Nov 2, 2026, 12:05 AM'),
        DateTime(2026, 11, 2, 0, 5),
      );
      expect(
        parseHevyDate('Nov 2, 2026, 12:05 PM'),
        DateTime(2026, 11, 2, 12, 5),
      );
      expect(parseHevyDate('2 Nov 2026, 18:32'), DateTime(2026, 11, 2, 18, 32));
      expect(
        parseHevyDate('2026-11-02T18:32:00'),
        DateTime(2026, 11, 2, 18, 32),
      );
      expect(parseHevyDate('yesterday'), isNull);
    });
  });
}
