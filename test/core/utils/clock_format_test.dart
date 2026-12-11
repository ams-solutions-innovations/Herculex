import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/core/utils/clock_text.dart';

void main() {
  group('use24hFor', () {
    test('system follows the platform', () {
      expect(use24hFor(ClockFormat.system, platformUses24h: true), isTrue);
      expect(use24hFor(ClockFormat.system, platformUses24h: false), isFalse);
    });

    test('the 12-hour and 24-hour choices ignore the platform', () {
      expect(use24hFor(ClockFormat.twelveHour, platformUses24h: true), isFalse);
      expect(
        use24hFor(ClockFormat.twentyFourHour, platformUses24h: false),
        isTrue,
      );
    });
  });

  group('ClockFormat.fromId', () {
    test('an unknown stored id falls back to system', () {
      expect(ClockFormat.fromId('13h'), ClockFormat.system);
      expect(ClockFormat.fromId(null), ClockFormat.system);
    });

    test('every format round-trips through its id', () {
      for (final f in ClockFormat.values) {
        expect(ClockFormat.fromId(f.id), f);
      }
    });
  });

  group('clockText', () {
    test('12-hour shows 18:05 as 6:05 PM', () {
      expect(clockText(DateTime(2026, 12, 8, 18, 5), use24h: false), '6:05 PM');
    });

    test('24-hour shows 6:05 PM as 18:05', () {
      expect(clockText(DateTime(2026, 12, 8, 18, 5), use24h: true), '18:05');
    });

    test('midnight and noon read right on a 12-hour clock', () {
      expect(
        clockText(DateTime(2026, 12, 8, 0, 30), use24h: false),
        '12:30 AM',
      );
      expect(
        clockText(DateTime(2026, 12, 8, 12, 0), use24h: false),
        '12:00 PM',
      );
    });

    test('24-hour pads the hour', () {
      expect(clockText(DateTime(2026, 12, 8, 6, 5), use24h: true), '06:05');
    });
  });

  testWidgets('formatClockTime follows the media setting', (tester) async {
    late String shown;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(alwaysUse24HourFormat: true),
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              shown = formatClockTime(context, DateTime(2026, 12, 8, 18, 5));
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(shown, '18:05');
  });
}
