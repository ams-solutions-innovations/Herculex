import 'package:herculex/core/utils/calendar_dates.dart';

/// `yyyy-MM-dd` → local midnight of that date.
DateTime parseIsoDay(String iso) {
  final p = iso.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

String formatIsoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// The date [days] calendar days after [iso] (before, when negative).
String addIsoDays(String iso, int days) =>
    formatIsoDay(parseIsoDay(iso).addDays(days));

/// 1 = Monday … 7 = Sunday, as [DateTime.weekday].
int isoWeekday(String iso) => parseIsoDay(iso).weekday;

/// Saturday or Sunday: the nights the weekend shift treats as free.
bool isFreeNight(String iso) => isoWeekday(iso) >= DateTime.saturday;
