/// Hand-checked translation of Hevy's built-in exercise names to Herculex
/// catalog slugs.
///
/// Name matching alone gets this badly wrong: Hevy writes "Front Raise
/// (Barbell)", and stripping the suffix lands it on Dumbbell Front Raise,
/// merging two PR histories. Hevy's own exercise library (its thumbnails show
/// the actual movement) was used to pick each target. A Hevy exercise with no
/// faithful Herculex row is deliberately absent: the importer then creates a
/// custom exercise under the Hevy name instead of guessing.
///
/// Every slug here is checked against `assets/data/exercises.json` by
/// `test/features/workout_import/hevy_exercise_map_test.dart`.
///
/// Pure Dart: no Flutter, no Drift.
library;

class HevyExerciseTarget {
  final String slug;

  /// Hevy records band and assistance as "weight". On these exercises that
  /// number is help, not load, and importing it as weight would invent PRs,
  /// so it is dropped and only the reps are kept.
  final bool dropWeight;

  const HevyExerciseTarget(this.slug, {this.dropWeight = false});
}

/// The Herculex exercise for a Hevy exercise title, or null when there is no
/// faithful match. Case-insensitive.
HevyExerciseTarget? hevyTargetFor(String hevyTitle) =>
    hevyExerciseTargets[hevyTitle.trim().toLowerCase()];

/// Keys are lowercase Hevy titles.
const hevyExerciseTargets = <String, HevyExerciseTarget>{
  // ── Chest ──
  'bench press (barbell)': HevyExerciseTarget('barbell-bench-press'),
  'bench press (dumbbell)': HevyExerciseTarget('dumbbell-bench-press'),
  'bench press - close grip (barbell)': HevyExerciseTarget(
    'close-grip-bench-press',
  ),
  'incline bench press (barbell)': HevyExerciseTarget('incline-barbell-bench'),
  'incline bench press (dumbbell)': HevyExerciseTarget(
    'incline-dumbbell-press',
  ),
  'incline bench press (smith machine)': HevyExerciseTarget(
    'smith-machine-incline-press',
  ),
  'decline bench press (barbell)': HevyExerciseTarget('decline-barbell-bench'),
  'decline bench press (dumbbell)': HevyExerciseTarget(
    'decline-dumbbell-press',
  ),
  'floor press (barbell)': HevyExerciseTarget('floor-press'),
  'chest press (machine)': HevyExerciseTarget('seated-chest-press-machine'),
  'incline chest press (machine)': HevyExerciseTarget('machine-incline-press'),
  'iso-lateral chest press (machine)': HevyExerciseTarget(
    'iso-lateral-chest-press',
  ),
  'chest fly (dumbbell)': HevyExerciseTarget('dumbbell-fly'),
  'cable fly crossovers': HevyExerciseTarget('cable-crossover'),
  'butterfly (pec deck)': HevyExerciseTarget('pec-deck-machine'),
  'chest dip': HevyExerciseTarget('chest-dips'),
  'triceps dip': HevyExerciseTarget('chest-dips'),
  'push up': HevyExerciseTarget('standard-push-up'),
  'incline push ups': HevyExerciseTarget('incline-push-up'),
  'decline push up': HevyExerciseTarget('decline-push-up'),
  'diamond push up': HevyExerciseTarget('diamond-push-up'),

  // ── Shoulders ──
  'overhead press (barbell)': HevyExerciseTarget('overhead-press'),
  'overhead press (dumbbell)': HevyExerciseTarget('dumbbell-overhead-press'),
  'shoulder press (dumbbell)': HevyExerciseTarget('dumbbell-overhead-press'),
  'seated overhead press (dumbbell)': HevyExerciseTarget(
    'dumbbell-overhead-press',
  ),
  'seated shoulder press (machine)': HevyExerciseTarget(
    'machine-shoulder-press',
  ),
  'arnold press (dumbbell)': HevyExerciseTarget('arnold-press'),
  'lateral raise (dumbbell)': HevyExerciseTarget('dumbbell-lateral-raise'),
  'lateral raise (machine)': HevyExerciseTarget('machine-lateral-raise'),
  'lateral raise (cable)': HevyExerciseTarget('cable-lateral-raise'),
  'front raise (dumbbell)': HevyExerciseTarget('front-raise-db'),
  'front raise (cable)': HevyExerciseTarget('cable-front-raise'),
  'front raise (plate)': HevyExerciseTarget('plate-front-raise'),
  'face pull': HevyExerciseTarget('face-pull'),
  'rear delt reverse fly (dumbbell)': HevyExerciseTarget(
    'dumbbell-rear-delt-fly',
  ),
  'rear delt reverse fly (cable)': HevyExerciseTarget('cable-rear-delt-fly'),
  'rear delt reverse fly (machine)': HevyExerciseTarget('reverse-pec-deck'),
  'shrug (barbell)': HevyExerciseTarget('barbell-shrug'),
  'shrug (dumbbell)': HevyExerciseTarget('dumbbell-shrug'),
  'upright row (barbell)': HevyExerciseTarget('upright-row-barbell'),
  'upright row (dumbbell)': HevyExerciseTarget('dumbbell-upright-row'),

  // ── Back ──
  'deadlift (barbell)': HevyExerciseTarget('conventional-deadlift'),
  'sumo deadlift': HevyExerciseTarget('sumo-deadlift'),
  'romanian deadlift (barbell)': HevyExerciseTarget('romanian-deadlift'),
  'romanian deadlift (dumbbell)': HevyExerciseTarget(
    'dumbbell-romanian-deadlift',
  ),
  'bent over row (barbell)': HevyExerciseTarget('barbell-row'),
  'pendlay row (barbell)': HevyExerciseTarget('pendlay-row'),
  'dumbbell row': HevyExerciseTarget('single-arm-dumbbell-row'),
  't bar row': HevyExerciseTarget('landmine-row'),
  'chest supported incline row (dumbbell)': HevyExerciseTarget(
    'dumbbell-incline-row',
  ),
  'seated row (machine)': HevyExerciseTarget(
    'seated-low-row-machine-chest-supported',
  ),
  'iso-lateral row (machine)': HevyExerciseTarget('machine-low-row'),
  'seated cable row - v grip (cable)': HevyExerciseTarget(
    'seated-cable-row-v-bar',
  ),
  'seated cable row - bar wide grip': HevyExerciseTarget(
    'seated-cable-row-wide',
  ),
  'lat pulldown (cable)': HevyExerciseTarget('lat-pulldown'),
  'lat pulldown - wide grip (cable)': HevyExerciseTarget(
    'lat-pulldown-wide-grip',
  ),
  'lat pulldown - close grip (cable)': HevyExerciseTarget('lat-pulldown-v-bar'),
  'reverse grip lat pulldown (cable)': HevyExerciseTarget(
    'lat-pulldown-reverse',
  ),
  'single arm lat pulldown': HevyExerciseTarget('single-arm-pulldown'),
  'straight arm lat pulldown (cable)': HevyExerciseTarget(
    'straight-arm-pulldown',
  ),
  'pullover (dumbbell)': HevyExerciseTarget('dumbbell-pullover'),
  'pull up': HevyExerciseTarget('pull-up'),
  'pull up (weighted)': HevyExerciseTarget('pull-up'),
  'negative pull up': HevyExerciseTarget('negative-pull-up'),
  // Hevy's assisted machine: Herculex reads this exercise's weight as
  // counterweight, so it is kept.
  'pull up (assisted)': HevyExerciseTarget(
    'assisted-pull-up-machine-wide-grip',
  ),
  'pull up (band)': HevyExerciseTarget(
    'band-assisted-pull-up-wide-grip',
    dropWeight: true,
  ),
  'chin up': HevyExerciseTarget('chin-up-supinated'),
  'chin up (weighted)': HevyExerciseTarget('chin-up-supinated'),
  'back extension (hyperextension)': HevyExerciseTarget(
    '45-degree-hyperextension',
  ),
  'back extension (weighted hyperextension)': HevyExerciseTarget(
    '45-degree-hyperextension',
  ),
  'good morning (barbell)': HevyExerciseTarget('good-morning'),
  'glute ham raise': HevyExerciseTarget('glute-ham-raise-ghr'),

  // ── Arms ──
  'bicep curl (barbell)': HevyExerciseTarget('barbell-bicep-curl'),
  'bicep curl (dumbbell)': HevyExerciseTarget('dumbbell-curl'),
  'bicep curl (cable)': HevyExerciseTarget('cable-bicep-curl'),
  'bicep curl (machine)': HevyExerciseTarget('seated-biceps-curl-machine'),
  'single arm curl (cable)': HevyExerciseTarget('single-arm-cable-bicep-curl'),
  'hammer curl (dumbbell)': HevyExerciseTarget('hammer-curl'),
  'hammer curl (cable)': HevyExerciseTarget('cable-hammer-curl'),
  'concentration curl': HevyExerciseTarget('concentration-curl'),
  'preacher curl (barbell)': HevyExerciseTarget('ez-bar-preacher-curl'),
  'preacher curl (dumbbell)': HevyExerciseTarget('dumbbell-preacher-curl'),
  'preacher curl (machine)': HevyExerciseTarget('machine-preacher-curl-seated'),
  'seated incline curl (dumbbell)': HevyExerciseTarget('incline-dumbbell-curl'),
  'spider curl (dumbbell)': HevyExerciseTarget('spider-curl'),
  'behind the back wrist curl (barbell)': HevyExerciseTarget(
    'behind-the-back-wrist-curl',
  ),
  'triceps pushdown': HevyExerciseTarget('tricep-pushdown-straight-bar'),
  'triceps rope pushdown': HevyExerciseTarget('tricep-pushdown-rope'),
  'reverse grip triceps pushdown': HevyExerciseTarget(
    'tricep-pushdown-reverse-grip',
  ),
  'single arm triceps pushdown (cable)': HevyExerciseTarget(
    'single-arm-cable-tricep-pushdown',
  ),
  'triceps rope pulldown single arm': HevyExerciseTarget(
    'single-arm-cable-tricep-pushdown',
  ),
  'overhead triceps extension (cable)': HevyExerciseTarget(
    'overhead-cable-tricep',
  ),
  'skullcrusher (barbell)': HevyExerciseTarget('skullcrusher'),
  'skullcrusher (dumbbell)': HevyExerciseTarget('dumbbell-skullcrusher'),
  'triceps extension (dumbbell)': HevyExerciseTarget(
    'overhead-dumbbell-tricep',
  ),
  'triceps kickback (dumbbell)': HevyExerciseTarget('dumbbell-tricep-kickback'),
  'triceps kickback (cable)': HevyExerciseTarget('cable-tricep-kickback'),
  'seated dip machine': HevyExerciseTarget('seated-dip-machine'),

  // ── Legs ──
  'squat (barbell)': HevyExerciseTarget('barbell-back-squat'),
  'squat (smith machine)': HevyExerciseTarget('smith-machine-squat'),
  'pause squat (barbell)': HevyExerciseTarget('paused-squat'),
  'front squat': HevyExerciseTarget('front-squat'),
  'goblet squat': HevyExerciseTarget('goblet-squat'),
  'kettlebell goblet squat': HevyExerciseTarget('goblet-squat'),
  'thruster (kettlebell)': HevyExerciseTarget('kettlebell-thruster'),
  'hack squat (machine)': HevyExerciseTarget('hack-squat-machine'),
  'leg press (machine)': HevyExerciseTarget('leg-press'),
  'bulgarian split squat': HevyExerciseTarget('bulgarian-split-squat'),
  'bulgarian split squat (dumbbell)': HevyExerciseTarget(
    'dumbbell-bulgarian-split-squat',
  ),
  'lunge (dumbbell)': HevyExerciseTarget('dumbbell-lunge'),
  'walking lunge (dumbbell)': HevyExerciseTarget('dumbbell-walking-lunge'),
  'reverse lunge (dumbbell)': HevyExerciseTarget('dumbbell-reverse-lunge'),
  'step up (dumbbell)': HevyExerciseTarget('dumbbell-step-up'),
  'leg extension (machine)': HevyExerciseTarget('leg-extension'),
  'seated leg curl (machine)': HevyExerciseTarget('seated-leg-curl'),
  'lying leg curl (machine)': HevyExerciseTarget('lying-leg-curl'),
  'nordic hamstrings curls': HevyExerciseTarget('nordic-hamstring-curl'),
  'hip thrust (barbell)': HevyExerciseTarget('barbell-hip-thrust'),
  'hip thrust (machine)': HevyExerciseTarget('hip-thrust-machine'),
  'glute bridge': HevyExerciseTarget('glute-bridge'),
  'hip adduction (machine)': HevyExerciseTarget('machine-adductor'),
  'hip abduction (machine)': HevyExerciseTarget('machine-abductor'),
  'calf extension (machine)': HevyExerciseTarget('seated-calf-raise'),
  'seated calf raise': HevyExerciseTarget('seated-calf-raise'),
  'standing calf raise': HevyExerciseTarget('standing-calf-raise'),
  'trap bar deadlift': HevyExerciseTarget('trap-bar-deadlift-low-handles'),
  'kettlebell swing': HevyExerciseTarget('kettlebell-swing'),

  // ── Core ──
  'ab wheel': HevyExerciseTarget('ab-wheel-rollout'),
  'cable crunch': HevyExerciseTarget('cable-crunch'),
  'crunch (machine)': HevyExerciseTarget('ab-crunch-machine'),
  'decline crunch': HevyExerciseTarget('decline-crunch'),
  'reverse crunch': HevyExerciseTarget('reverse-crunch'),
  'hanging leg raise': HevyExerciseTarget('hanging-leg-raise'),
  'plank': HevyExerciseTarget('plank'),
  'side plank': HevyExerciseTarget('side-plank'),
  'dead bug': HevyExerciseTarget('dead-bug'),
  'russian twist (weighted)': HevyExerciseTarget('dumbbell-russian-twist'),

  // ── Cardio ──
  'treadmill': HevyExerciseTarget('treadmill-running'),
  'rowing machine': HevyExerciseTarget('rowing-erg'),
  'cycling': HevyExerciseTarget('outdoor-cycling'),
  'running': HevyExerciseTarget('outdoor-run'),
  'jump rope': HevyExerciseTarget('jump-rope'),
  'elliptical trainer': HevyExerciseTarget('elliptical'),
  'stair machine': HevyExerciseTarget('stair-climber'),
  'air bike': HevyExerciseTarget('air-bike'),
  'ski erg': HevyExerciseTarget('ski-erg'),
};
