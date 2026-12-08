import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

SleepSample _s(
  SleepStage? stage,
  DateTime from,
  DateTime to, [
  String source = 'watch',
]) => (from: from, to: to, stage: stage, source: source);

void main() {
  DateTime at(int day, int hour, [int minute = 0]) =>
      DateTime(2026, 12, day, hour, minute);

  test('a watch night gives bedtime, wake time and stages', () {
    final detail = sleepNightDetails([
      _s(SleepStage.light, at(6, 23), at(7, 2)),
      _s(SleepStage.deep, at(7, 2), at(7, 3)),
      _s(SleepStage.awake, at(7, 3), at(7, 3, 30)),
      _s(SleepStage.rem, at(7, 3, 30), at(7, 5)),
      // Lying awake before getting up is not part of the night.
      _s(SleepStage.awake, at(7, 5), at(7, 5, 20)),
    ])['2026-12-07']!;

    expect(detail.bedtime, at(6, 23));
    expect(detail.wakeTime, at(7, 5));
    expect(detail.hoursOf(SleepStage.light), 3);
    expect(detail.hoursOf(SleepStage.deep), 1);
    expect(detail.hoursOf(SleepStage.rem), 1.5);
    expect(detail.hoursOf(SleepStage.awake), 0.5);
    expect(detail.segments.map((s) => s.stage), [
      SleepStage.light,
      SleepStage.deep,
      SleepStage.awake,
      SleepStage.rem,
    ]);
  });

  test('a nap does not become the wake time', () {
    final detail = sleepNightDetails([
      _s(null, at(6, 23, 30), at(7, 3)),
      _s(null, at(7, 4), at(7, 7, 15)),
      _s(null, at(7, 14), at(7, 14, 40)),
    ])['2026-12-07']!;

    expect(detail.bedtime, at(6, 23, 30));
    expect(detail.wakeTime, at(7, 7, 15));
    expect(detail.segments, isEmpty);
    expect(detail.hoursOf(SleepStage.deep), isNull);
  });

  test('stages come from the one source that recorded the most', () {
    final detail = sleepNightDetails([
      _s(null, at(6, 22, 45), at(7, 7), 'phone'),
      _s(SleepStage.light, at(6, 23), at(7, 5), 'watch'),
      _s(SleepStage.deep, at(7, 5), at(7, 6), 'watch'),
      _s(SleepStage.rem, at(7, 1), at(7, 2), 'ring'),
    ])['2026-12-07']!;

    expect(detail.bedtime, at(6, 22, 45));
    expect(detail.wakeTime, at(7, 7));
    expect(detail.hoursOf(SleepStage.light), 6);
    expect(detail.hoursOf(SleepStage.deep), 1);
    expect(detail.hoursOf(SleepStage.rem), 0);
  });

  test('awake time alone is no night', () {
    expect(
      sleepNightDetails([_s(SleepStage.awake, at(7, 1), at(7, 2))]),
      isEmpty,
    );
  });
}
