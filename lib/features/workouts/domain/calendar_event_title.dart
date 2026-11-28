import 'package:herculex/features/programs/domain/session_completion.dart';

/// Calendar event title for a workout: the session's own name and its emoji,
/// e.g. "Upper 💪" — short enough to read in a month view, with no app
/// prefix. A finished session gets a trailing ✅.
///
/// Events are matched by the `[herculex_workout_id:…]` marker in their
/// description, never by title, so the wording can change freely.
String calendarEventTitle(
  String name, {
  required bool done,
  double? completion,
}) {
  final trimmed = name.trim().isEmpty ? 'Workout' : name.trim();
  final base = '$trimmed ${calendarEmojiForDay(trimmed)}';
  if (!done) return base;
  return SessionCompletion.isPartial(completion)
      ? '$base ✅ ${SessionCompletion.label(completion!)}'
      : '$base ✅';
}

/// An emoji for a session, guessed from its name.
String calendarEmojiForDay(String dayName) {
  final name = dayName.toLowerCase();
  bool any(List<String> words) => words.any(name.contains);
  if (any(['leg', 'squat', 'lower', 'quad'])) return '🦵';
  if (any(['push', 'upper', 'arm', 'chest', 'bench', 'shoulder', 'press'])) {
    return '💪';
  }
  if (any(['pull', 'back', 'row', 'deadlift'])) return '🏋️';
  if (any(['core', 'abs', 'cardio'])) return '🧘';
  return '🗓️';
}
