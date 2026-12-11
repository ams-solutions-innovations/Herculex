/// A clock time as text, for places with no widget tree to ask (insight copy,
/// notifications). Screens use `formatClockTime` instead, which follows the
/// locale; this follows only [use24h].
///
/// `18:05` on a 24-hour clock, `6:05 PM` on a 12-hour one.
String clockText(DateTime t, {required bool use24h}) {
  final minute = t.minute.toString().padLeft(2, '0');
  if (use24h) return '${t.hour.toString().padLeft(2, '0')}:$minute';
  final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$hour:$minute ${t.hour < 12 ? 'AM' : 'PM'}';
}
