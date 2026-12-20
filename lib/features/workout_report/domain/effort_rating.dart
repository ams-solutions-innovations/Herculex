/// How hard a finished workout felt, 1–10 (stored in `workout_sessions.session_rpe`).
///
/// The same scale the sleep intelligence reads (`hardSessionRpe`), so what the
/// user taps here feeds recovery advice with no conversion.
const int minEffort = 1;
const int maxEffort = 10;

/// Clamps to the scale; null stays "not rated".
int? normalizeEffort(int? value) =>
    value == null ? null : value.clamp(minEffort, maxEffort);

/// The word that goes with a rating. Bands follow the usual RPE reading:
/// 1–3 easy, 4–6 moderate, 7–8 hard, 9–10 all out.
String effortLabel(int effort) => switch (normalizeEffort(effort)!) {
  <= 3 => 'Easy',
  <= 6 => 'Moderate',
  <= 8 => 'Hard',
  _ => 'All out',
};
