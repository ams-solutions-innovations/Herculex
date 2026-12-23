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

  /// Entries [daysAfter] days after [first].
  List<DateTime> on(Iterable<int> daysAfter) => [
    for (final d in daysAfter) DateTime(2026, 11, 1 + d),
  ];
  Iterable<int> run(int from, int count, [int step = 1]) => [
    for (var i = 0; i < count; i++) from + i * step,
  ];

  group('entries, not just their ends', () {
    test('one old entry and a recent burst is not solid', () {
      expect(confidenceForDays(on([0, 58, 60])), Confidence.early);
      // Three weeks of daily entries fill four weeks; the old one a fifth.
      expect(confidenceForDays(on([0, ...run(60, 21)])), Confidence.early);
      // Given newest first, it reads the same.
      expect(
        confidenceForDays(on([0, ...run(60, 21)]).reversed),
        Confidence.early,
      );
    });

    test('an unbroken six weeks is solid', () {
      expect(confidenceForDays(on(run(0, 8, 7))), Confidence.solid);
      // Entries three weeks apart are too few weeks to call solid.
      expect(confidenceForDays(on([0, 21, 42])), Confidence.early);
    });

    test('a long history survives a break', () {
      expect(
        confidenceForDays(on([...run(0, 10, 7), 110, 112])),
        Confidence.solid,
      );
    });

    test('the floors still hold', () {
      expect(confidenceForDays(on([])), Confidence.hidden);
      expect(confidenceForDays(on([0, 13])), Confidence.hidden);
      expect(confidenceForDays(on([0, 14])), Confidence.early);
    });

    test('two sessions are no link, however far apart', () {
      expect(confidenceForSessions(on([0, 20])), Confidence.hidden);
      expect(confidenceForSessions(on([0, 10, 20])), Confidence.early);
    });
  });
}
