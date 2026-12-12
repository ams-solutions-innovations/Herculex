import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/night_heart_rate.dart';

void main() {
  test("the night's lowest is shown first", () {
    final hr = NightHeartRate.of(lowest: 48, sleeping: 55, dailyResting: 61);

    expect(hr?.bpm, 48);
    expect(hr?.source, NightHeartRateSource.lowest);
  });

  test('without a lowest, the average over the night', () {
    final hr = NightHeartRate.of(sleeping: 55, dailyResting: 61);

    expect(hr?.bpm, 55);
    expect(hr?.source, NightHeartRateSource.sleeping);
  });

  test("without night vitals, the health app's daily resting figure", () {
    final hr = NightHeartRate.of(dailyResting: 61);

    expect(hr?.bpm, 61);
    expect(hr?.source, NightHeartRateSource.dailyResting);
  });

  test('nothing measured is no figure, not a zero', () {
    expect(NightHeartRate.of(), isNull);
  });
}
