import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_day.dart';

/// A sleep day that stays put. The real one reads the sleep record and
/// re-reads at midnight, at the cut-off and when the evening starts, which
/// needs a database and leaves a timer pending when a test ends.
class _FixedSleepDay extends SleepDayNotifier {
  _FixedSleepDay(this.day);

  final SleepDay day;

  @override
  SleepDay build() => day;
}

/// Pins [sleepDayProvider] to [day], timer-free.
Override fixedSleepDay(SleepDay day) =>
    sleepDayProvider.overrideWith(() => _FixedSleepDay(day));

/// Pins [sleepDayProvider] to what [sleepDayFor] says for [now], which is what
/// the test's fake clock reads.
Override fixedSleepDayAt(DateTime now) => fixedSleepDay(sleepDayFor(now));
