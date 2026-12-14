import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/domain/night_notes.dart';
import 'package:herculex/features/sleep/domain/night_picture.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

/// Stages laid end to end from 23:00, as (stage, minutes).
List<SleepSegment> _night(List<(SleepStage, int)> parts) {
  var at = DateTime(2026, 12, 8, 23);
  return [
    for (final (stage, minutes) in parts)
      () {
        final from = at;
        at = at.add(Duration(minutes: minutes));
        return (stage: stage, from: from, to: at);
      }(),
  ];
}

SleepRecord _record({DateTime? bedtime, DateTime? wakeTime}) => SleepRecord(
  dateIso: '2026-12-09',
  totalHours: 7,
  targetHours: 8,
  bedtime: bedtime,
  wakeTime: wakeTime,
);

void main() {
  final usual = _night([
    (SleepStage.light, 30),
    (SleepStage.deep, 42),
    (SleepStage.light, 120),
    (SleepStage.awake, 4),
    (SleepStage.rem, 10),
    (SleepStage.light, 90),
    (SleepStage.awake, 3),
    (SleepStage.rem, 45),
    (SleepStage.light, 60),
    (SleepStage.awake, 5),
    (SleepStage.light, 20),
  ]);

  group('notes', () {
    test('point at deep sleep, late REM and the wake-ups, in order', () {
      final notes = nightNotes(usual);

      expect(notes.map((n) => n.kind), [
        NightNoteKind.deepBlock,
        NightNoteKind.lateRem,
        NightNoteKind.wakeUps,
      ]);
      expect(
        notes[0].text,
        'Your longest deep stretch was 42 min, early in the night.',
      );
      expect(
        notes[1].text,
        'REM grew toward morning: 45 min of it came in the second half.',
      );
      expect(notes[2].text, '3 short wake-ups, 12 min in all.');
    });

    test('a long stretch awake is not called short', () {
      final notes = nightNotes(
        _night([
          (SleepStage.light, 60),
          (SleepStage.awake, 25),
          (SleepStage.light, 60),
        ]),
      );

      expect(notes.single.text, 'You were awake for 25 min in one go.');
    });

    test('time awake before sleep and after waking is not a wake-up', () {
      final segments = _night([
        (SleepStage.awake, 15),
        (SleepStage.light, 60),
        (SleepStage.awake, 10),
      ]);

      expect(awakenings(segments), isEmpty);
      expect(nightNotes(segments), isEmpty);
    });

    test('no stages, no notes', () {
      expect(nightNotes(const []), isEmpty);
    });
  });

  group('picture', () {
    final bed = DateTime(2026, 12, 8, 22, 50);
    final wake = DateTime(2026, 12, 9, 7, 30);

    test('stages give a staged night across the whole time in bed', () {
      final picture = nightPictureFor(
        _record(bedtime: bed, wakeTime: wake),
        _night([(SleepStage.light, 30), (SleepStage.light, 30)]),
      );

      expect(picture, isA<StagedNight>());
      final staged = picture as StagedNight;
      expect(staged.from, bed);
      expect(staged.to, wake);
      expect(staged.segments, hasLength(1), reason: 'same stage is joined');
    });

    test('times without stages give a timed night', () {
      final picture = nightPictureFor(
        _record(bedtime: bed, wakeTime: wake),
        const [],
      );

      expect(picture, isA<TimedNight>());
    });

    test('hours alone give an untimed night', () {
      expect(nightPictureFor(_record(), const []), isA<UntimedNight>());
    });
  });
}
