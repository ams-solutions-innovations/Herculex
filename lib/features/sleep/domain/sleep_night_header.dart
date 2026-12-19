import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:intl/intl.dart';

/// Recorded sleep belongs to the wake date. Tonight starts on that same date.
String sleepNightHeader(DateTime sleepDate, {bool tonight = false}) {
  final start = tonight ? sleepDate : sleepDate.addDays(-1);
  final end = start.addDays(1);
  final first = DateFormat(start.month == end.month ? 'EEE d' : 'EEE d MMM');
  final last = DateFormat('EEE d MMM');
  final label = tonight ? 'Tonight' : 'Last night';
  return '$label, ${first.format(start)} to ${last.format(end)}';
}
