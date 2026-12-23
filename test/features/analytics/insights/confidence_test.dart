import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';

void main() {
  final first = DateTime(2026, 11, 1);
  Confidence after(int days) =>
      confidenceForSpan(first, DateTime(2026, 11, 1 + days));

  test('a claim needs two weeks before it shows', () {
    expect(after(13), Confidence.hidden);
    expect(after(14), Confidence.early);
  });

  test('it is solid from six weeks', () {
    expect(after(41), Confidence.early);
    expect(after(42), Confidence.solid);
  });

  test('days are calendar days across the autumn clock change', () {
    // 14 calendar days, one of them 25 hours long.
    expect(
      confidenceForSpan(DateTime(2026, 10, 18), DateTime(2026, 11, 1)),
      Confidence.early,
    );
    // A time of day never adds or takes a day.
    expect(
      confidenceForSpan(
        DateTime(2026, 10, 18, 23, 59),
        DateTime(2026, 10, 31, 0, 1),
      ),
      Confidence.hidden,
    );
  });
}
