/// Which part of the body a planned session trains, from its name and the
/// working sets of each exercise's main muscle.
///
/// [upper] means both pushing and pulling: a push day or a pull day on its own
/// is not an upper day.
enum SessionFocus { upper, lower, push, pull, mixed, unknown }

/// Share of leg sets from which a session counts as a leg day.
const _lowerShare = 0.6;

/// Share of leg sets an upper, push or pull day may carry.
const _maxLegShareForUpper = 0.25;

/// What each of push and pull needs, of the two together, to count as both.
const _bothSidesShare = 0.25;

const _legs = {
  'Quads',
  'Hamstrings',
  'Glutes',
  'Calves',
  'Adductors',
  'Abductors',
  'Hip Flexors',
  'Tibialis',
};
const _push = {
  'Chest',
  'Serratus',
  'Front Delts',
  'Side Delts',
  'Shoulders',
  'Triceps',
};
const _pull = {
  'Back',
  'Lats',
  'Rhomboids',
  'Traps',
  'Rear Delts',
  'Biceps',
  'Brachialis',
};

final _saysUpper = RegExp(r'\bupper\b', caseSensitive: false);
final _saysLegs = RegExp(r'\b(leg|legs|lower)\b', caseSensitive: false);

SessionFocus classifySession({
  required String name,
  required List<({String muscle, int sets})> exercises,
}) {
  if (_saysUpper.hasMatch(name)) return SessionFocus.upper;

  var total = 0;
  var legs = 0;
  var push = 0;
  var pull = 0;
  for (final e in exercises) {
    total += e.sets;
    if (_legs.contains(e.muscle)) legs += e.sets;
    if (_push.contains(e.muscle)) push += e.sets;
    if (_pull.contains(e.muscle)) pull += e.sets;
  }

  if (total == 0) {
    return _saysLegs.hasMatch(name) ? SessionFocus.lower : SessionFocus.unknown;
  }
  final legShare = legs / total;
  if (legShare >= _lowerShare) return SessionFocus.lower;
  final upperSets = push + pull;
  if (legShare > _maxLegShareForUpper || upperSets == 0) {
    return SessionFocus.mixed;
  }
  if (push < upperSets * _bothSidesShare) return SessionFocus.pull;
  if (pull < upperSets * _bothSidesShare) return SessionFocus.push;
  return SessionFocus.upper;
}
