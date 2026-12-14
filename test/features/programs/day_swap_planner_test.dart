// Bringing the next upper day to today: what moves where, and what never does.

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/programs/domain/day_swap_planner.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/programs/domain/session_focus.dart';

final _today = DateTime(2026, 12, 14);

SwapSession _s(
  int id,
  int day,
  String title, {
  SessionFocus focus = SessionFocus.mixed,
  String status = ScheduleStatus.planned,
}) => SwapSession(
  id: id,
  date: _today.addDays(day),
  status: status,
  title: title,
  focus: focus,
);

SwapSession _legs(int id, int day) =>
    _s(id, day, 'Legs', focus: SessionFocus.lower);
SwapSession _upper(int id, int day) =>
    _s(id, day, 'Upper', focus: SessionFocus.upper);

/// Each move as "title fromDay>toDay".
List<String> _moves(DaySwapPlan? plan) => [
  for (final m in plan?.moves ?? const <SessionMove>[])
    '${m.title} ${_today.calendarDaysUntil(m.from)}'
        '>${_today.calendarDaysUntil(m.to)}',
];

DaySwapPlan? _plan(List<SwapSession> sessions, {Set<String> off = const {}}) =>
    planUpperDaySwap(sessions: sessions, today: _today, daysOffIso: off);

void main() {
  test('the upper day comes today and the days between shift along', () {
    final plan = _plan([
      _legs(1, 0),
      _s(2, 1, 'Pull', focus: SessionFocus.pull),
      _upper(3, 2),
    ]);

    expect(_moves(plan), ['Upper 2>0', 'Legs 0>1', 'Pull 1>2']);
    expect(plan!.restDayUsed, isNull);
  });

  test('the shift stops at the first rest day and says so', () {
    final plan = _plan([
      _legs(1, 0),
      _s(2, 2, 'Pull', focus: SessionFocus.pull),
      _upper(3, 3),
    ]);

    expect(_moves(plan), ['Upper 3>0', 'Legs 0>1']);
    expect(plan!.restDayUsed, _today.addDays(1));
  });

  test('nothing past the upper day moves', () {
    final plan = _plan([_legs(1, 0), _upper(2, 1), _legs(3, 2)]);

    expect(_moves(plan), ['Upper 1>0', 'Legs 0>1']);
    expect(plan!.restDayUsed, isNull);
  });

  test('a finished or skipped session stays and is stepped over', () {
    for (final status in [ScheduleStatus.done, ScheduleStatus.skipped]) {
      final plan = _plan([
        _legs(1, 0),
        _s(2, 1, 'Push', status: status),
        _upper(3, 3),
      ]);

      expect(_moves(plan), ['Upper 3>0', 'Legs 0>2'], reason: status);
    }
  });

  test('a day off is not a free day', () {
    final plan = _plan(
      [_legs(1, 0), _upper(2, 4)],
      off: {'2026-12-15', '2026-12-16'},
    );

    expect(_moves(plan), ['Upper 4>0', 'Legs 0>3']);
  });

  test('a day with two sessions moves as one', () {
    final plan = _plan([
      _legs(1, 0),
      _s(2, 0, 'Core'),
      _s(3, 1, 'Pull', focus: SessionFocus.pull),
      _s(4, 1, 'Cardio'),
      _upper(5, 2),
    ]);

    expect(_moves(plan), [
      'Upper 2>0',
      'Legs 0>1',
      'Core 0>1',
      'Pull 1>2',
      'Cardio 1>2',
    ]);
  });

  test('a session already dragged here can move again', () {
    final plan = _plan([
      _s(1, 0, 'Legs', focus: SessionFocus.lower, status: ScheduleStatus.moved),
      _upper(2, 1),
    ]);

    expect(_moves(plan), ['Upper 1>0', 'Legs 0>1']);
  });

  test('the next upper day is the one taken', () {
    final plan = _plan([_legs(1, 0), _upper(2, 5), _upper(3, 3)]);

    expect(_moves(plan).first, 'Upper 3>0');
  });

  test('nothing to swap without an upper day ahead', () {
    expect(
      _plan([_legs(1, 0), _s(2, 1, 'Pull', focus: SessionFocus.pull)]),
      isNull,
    );
    expect(_plan([_legs(1, 0), _upper(2, -1)]), isNull);
  });

  test('nothing to swap once today is started or done', () {
    for (final status in [ScheduleStatus.done, ScheduleStatus.inProgress]) {
      expect(
        _plan([_legs(1, 0), _s(2, 0, 'Arms', status: status), _upper(3, 2)]),
        isNull,
        reason: status,
      );
    }
  });

  test('nothing to swap when today holds no planned session', () {
    expect(_plan([_upper(1, 2)]), isNull);
    expect(
      _plan([_s(1, 0, 'Legs', status: ScheduleStatus.skipped), _upper(2, 2)]),
      isNull,
    );
  });

  test('no session is lost and no day is stacked', () {
    final sessions = [
      _legs(1, 0),
      _s(2, 1, 'A'),
      _s(3, 2, 'B', status: ScheduleStatus.done),
      _s(4, 3, 'C'),
      _s(5, 4, 'D'),
      _upper(6, 5),
      _s(7, 6, 'E'),
    ];
    final plan = _plan(sessions)!;
    final after = {
      for (final s in sessions) s.id: _today.calendarDaysUntil(s.date),
      for (final m in plan.moves) m.id: _today.calendarDaysUntil(m.to),
    };

    expect(after, hasLength(sessions.length));
    expect(after.values.toSet(), hasLength(sessions.length));
    expect(after[3], 2);
    expect(after[7], 6);
  });
}
