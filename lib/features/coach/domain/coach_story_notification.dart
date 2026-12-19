const _payloadPrefix = 'coach_story:';
final _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Carried by the morning story notification; the date is the day it is for.
String coachStoryPayload(String dateIso) => '$_payloadPrefix$dateIso';

/// The day a payload is for, or null when it is not a story notification.
String? coachStoryDateFromPayload(String? payload) {
  if (payload == null || !payload.startsWith(_payloadPrefix)) return null;
  final dateIso = payload.substring(_payloadPrefix.length);
  return _isoDate.hasMatch(dateIso) ? dateIso : null;
}

/// Which notification the app sends in the morning.
enum MorningPing { none, checkIn, story }

/// One morning ping, never two: the check-in when it is on, and the story
/// opens after it is answered. The story is sent on its own only when the
/// check-in is off.
MorningPing morningPingFor({
  required bool checkInEnabled,
  required bool storyEnabled,
}) {
  if (checkInEnabled) return MorningPing.checkIn;
  return storyEnabled ? MorningPing.story : MorningPing.none;
}
