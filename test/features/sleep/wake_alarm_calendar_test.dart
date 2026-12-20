// The calendar is read for the alarm only when the person has already agreed,
// read-only, and a failed read is "no event", never a crash.

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/sleep/application/wake_alarm_providers.dart';
import 'package:herculex/features/sleep/data/device_calendar_events_source.dart';
import 'package:herculex/features/sleep/domain/calendar_first_event.dart';

import '../../support/fake_clock.dart';
import '../../support/fixed_sleep_day.dart';

class _FakeSource implements CalendarEventsSource {
  _FakeSource({this.allowed = true, this.slots = const [], this.fails = false});

  final bool allowed;
  final List<CalendarSlot> slots;
  final bool fails;
  int canReadCalls = 0;
  final asked = <DateTime>[];

  @override
  Future<bool> canRead() async {
    canReadCalls++;
    return allowed;
  }

  @override
  Future<List<CalendarSlot>> slotsOn(DateTime day) async {
    asked.add(day);
    if (fails) {
      throw PlatformException(code: 'boom', message: 'My secret title');
    }
    return slots;
  }
}

CalendarSlot _event(int hour, [int minute = 0]) => CalendarSlot(
  start: DateTime(2026, 12, 21, hour, minute),
  end: DateTime(2026, 12, 21, hour + 1, minute),
  allDay: false,
  declined: false,
  canceled: false,
  isHerculex: false,
);

void main() {
  final now = DateTime(2026, 12, 20, 21);

  ProviderContainer containerFor(CalendarEventsSource? source) {
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(FakeClock(now)),
        fixedSleepDayAt(now),
        calendarEventsSourceProvider.overrideWithValue(source),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('without consent the calendar is asked once and never read', () async {
    final source = _FakeSource(allowed: false, slots: [_event(7)]);
    final c = containerFor(source);
    expect(await c.read(firstCalendarEventTomorrowProvider.future), isNull);
    expect(source.canReadCalls, 1);
    expect(source.asked, isEmpty);
  });

  test('with consent it gives the earliest event tomorrow', () async {
    final source = _FakeSource(slots: [_event(14), _event(8, 30)]);
    final c = containerFor(source);
    expect(
      await c.read(firstCalendarEventTomorrowProvider.future),
      DateTime(2026, 12, 21, 8, 30),
    );
    expect(source.asked, [DateTime(2026, 12, 21)]);
  });

  test('where there is no phone calendar it is simply no event', () async {
    final c = containerFor(null);
    expect(await c.read(firstCalendarEventTomorrowProvider.future), isNull);
  });

  test('a calendar that cannot be read is no event, not an error', () async {
    final c = containerFor(_FakeSource(fails: true));
    expect(await c.read(firstCalendarEventTomorrowProvider.future), isNull);
  });

  group('DeviceCalendarEventsSource', () {
    const channel = MethodChannel('plugins.builttoroam.com/device_calendar');
    final calls = <String>[];

    void phone({required Object? hasPermissions}) {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            return call.method == 'hasPermissions' ? hasPermissions : null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
    }

    test('canRead follows the plugin and never asks', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      phone(hasPermissions: false);
      expect(await DeviceCalendarEventsSource().canRead(), isFalse);
      phone(hasPermissions: true);
      expect(await DeviceCalendarEventsSource().canRead(), isTrue);
      expect(calls, ['hasPermissions']);
      expect(calls, isNot(contains('requestPermissions')));
    });

    test('a plugin that throws means no access', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async => throw PlatformException(code: 'x'),
          );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      expect(await DeviceCalendarEventsSource().canRead(), isFalse);
    });
  });
}
