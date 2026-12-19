import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/domain/sleep_latency.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

SleepSegment _seg(SleepStage stage, DateTime from, int minutes) =>
    (stage: stage, from: from, to: from.add(Duration(minutes: minutes)));

/// A night in bed at 23:00 on [day], awake for [awakeMin] minutes, then light.
List<SleepSegment> _night(int day, int awakeMin) {
  final bed = DateTime(2026, 12, day, 23);
  return [
    _seg(SleepStage.awake, bed, awakeMin),
    _seg(SleepStage.light, bed.add(Duration(minutes: awakeMin)), 120),
  ];
}

void main() {
  group('fallAsleepMinutes', () {
    test('is the median of the nights that recorded going to bed', () {
      final nights = [_night(1, 10), _night(2, 20), _night(3, 30)];
      expect(fallAsleepMinutes(nights), 20);
    });

    test('falls back to 15 minutes with fewer than three usable nights', () {
      expect(fallAsleepMinutes([_night(1, 40), _night(2, 40)]), 15);
      expect(fallAsleepMinutes(const []), 15);
    });

    test('ignores a night whose first stretch is not awake', () {
      // A source that only reports sleep says nothing about falling asleep.
      final asleepFromBed = [
        _seg(SleepStage.light, DateTime(2026, 12, 4, 23), 120),
      ];
      final nights = [asleepFromBed, asleepFromBed, asleepFromBed];
      expect(fallAsleepMinutes(nights), 15);
    });

    test('ignores a night that was never followed by sleep', () {
      final awakeOnly = [_seg(SleepStage.awake, DateTime(2026, 12, 4, 23), 60)];
      expect(fallAsleepMinutes([awakeOnly, _night(1, 10), _night(2, 12)]), 15);
    });

    test('drops a stretch longer than 90 minutes as not falling asleep', () {
      final nights = [
        _night(1, 120),
        _night(2, 10),
        _night(3, 20),
        _night(4, 30),
      ];
      expect(fallAsleepMinutes(nights), 20);
    });

    test('keeps the answer between 5 and 60 minutes', () {
      expect(fallAsleepMinutes([_night(1, 1), _night(2, 2), _night(3, 3)]), 5);
      expect(
        fallAsleepMinutes([_night(1, 80), _night(2, 85), _night(3, 90)]),
        60,
      );
    });

    test('reads only the newest 14 nights', () {
      final recent = [for (var i = 1; i <= 14; i++) _night(i, 10)];
      final old = [for (var i = 15; i <= 28; i++) _night(i, 40)];
      expect(fallAsleepMinutes([...recent, ...old]), 10);
    });

    test('reads segments given out of order', () {
      final shuffled = _night(1, 20).reversed.toList();
      expect(fallAsleepMinutes([shuffled, shuffled, shuffled]), 20);
    });
  });
}
