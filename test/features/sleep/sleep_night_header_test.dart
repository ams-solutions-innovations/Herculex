import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/sleep_night_header.dart';

void main() {
  test(
    'the sleep date is the wake date for last night and start for tonight',
    () {
      final date = DateTime(2026, 12, 19);
      expect(sleepNightHeader(date), 'Last night, Fri 18 to Sat 19 Dec');
      expect(
        sleepNightHeader(date, tonight: true),
        'Tonight, Sat 19 to Sun 20 Dec',
      );
    },
  );

  test('month and year boundaries name both months', () {
    expect(
      sleepNightHeader(DateTime(2027, 1, 1)),
      'Last night, Thu 31 Dec to Fri 1 Jan',
    );
    expect(
      sleepNightHeader(DateTime(2028, 3, 1)),
      'Last night, Tue 29 Feb to Wed 1 Mar',
    );
  });
}
