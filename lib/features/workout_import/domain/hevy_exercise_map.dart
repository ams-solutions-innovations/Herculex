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
  'bench press (smith machine)': HevyExerciseTarget('smith-machine-bench'),
  'chest press (machine)': HevyExerciseTarget('seated-chest-press-machine'),
  'incline chest press (machine)': HevyExerciseTarget('machine-incline-press'),
  'iso-lateral chest press (machine)': HevyExerciseTarget(
    'iso-lateral-chest-press',
  ),
  'chest fly (dumbbell)': HevyExerciseTarget('dumbbell-fly'),
  'cable fly crossovers': HevyExerciseTarget('cable-crossover'),
  'butterfly (pec deck)': HevyExerciseTarget('pec-deck-machine'),
  'chest dip': HevyExerciseTarget('chest-dips'),
  'chest dip (weighted)': HevyExerciseTarget('chest-dips'),
  'triceps dip': HevyExerciseTarget('chest-dips'),
  'push up': HevyExerciseTarget('standard-push-up'),
  'incline push ups': HevyExerciseTarget('incline-push-up'),
  'decline push up': HevyExerciseTarget('decline-push-up'),
  'diamond push up': HevyExerciseTarget('diamond-push-up'),
  'bench press - wide grip (barbell)': HevyExerciseTarget(
    'wide-grip-bench-press',
  ),
  'bench press (cable)': HevyExerciseTarget('cable-bench-press'),
  'feet up bench press (barbell)': HevyExerciseTarget('larsen-press'),
  'decline bench press (machine)': HevyExerciseTarget('machine-decline-press'),
  'decline bench press (smith machine)': HevyExerciseTarget(
    'smith-machine-decline-press',
  ),
  'chest press (band)': HevyExerciseTarget('standing-band-chest-press'),
  'dumbbell squeeze press': HevyExerciseTarget('dumbbell-squeeze-press'),
  'hex press (dumbbell)': HevyExerciseTarget('dumbbell-squeeze-press'),
  'incline chest fly (dumbbell)': HevyExerciseTarget('incline-dumbbell-fly'),
  'decline chest fly (dumbbell)': HevyExerciseTarget('decline-dumbbell-fly'),
  'chest fly (machine)': HevyExerciseTarget('pec-deck-machine'),
  'chest fly (band)': HevyExerciseTarget('band-fly'),
  'chest fly (suspension)': HevyExerciseTarget('trx-fly'),
  'low cable fly crossovers': HevyExerciseTarget('cable-fly-low-to-high'),
  'single arm cable crossover': HevyExerciseTarget(
    'single-arm-cable-crossover',
  ),
  'seated chest flys (cable)': HevyExerciseTarget('seated-cable-chest-fly'),
  'plate press': HevyExerciseTarget('standing-plate-press'),
  'plate squeeze (svend press)': HevyExerciseTarget('svend-press'),
  'triceps dip (weighted)': HevyExerciseTarget('chest-dips'),
  'chest dip (assisted)': HevyExerciseTarget(
    'assisted-dip-machine',
    dropWeight: true,
  ),
  'triceps dip (assisted)': HevyExerciseTarget(
    'assisted-dip-machine',
    dropWeight: true,
  ),
  'floor triceps dip': HevyExerciseTarget('floor-triceps-dip'),
  'push up (weighted)': HevyExerciseTarget('standard-push-up'),
  'clap push ups': HevyExerciseTarget('clap-push-up'),
  'one arm push up': HevyExerciseTarget('one-arm-push-up'),
  'plank pushup': HevyExerciseTarget('plank-push-up'),

  // ── Shoulders ──
  'overhead press (barbell)': HevyExerciseTarget('overhead-press'),
  'standing military press (barbell)': HevyExerciseTarget('overhead-press'),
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
  'seated overhead press (barbell)': HevyExerciseTarget(
    'seated-barbell-overhead-press',
  ),
  'shoulder press (machine plates)': HevyExerciseTarget(
    'plate-loaded-shoulder-press',
  ),
  'kettlebell shoulder press': HevyExerciseTarget('kettlebell-overhead-press'),
  'overhead press (smith machine)': HevyExerciseTarget('smith-machine-ohp'),
  'around the world': HevyExerciseTarget('dumbbell-around-the-world'),
  'single arm landmine press (barbell)': HevyExerciseTarget('landmine-press'),
  'seated lateral raise (dumbbell)': HevyExerciseTarget(
    'seated-dumbbell-lateral-raise',
  ),
  'single arm lateral raise (cable)': HevyExerciseTarget(
    'single-arm-cable-lateral-raise',
  ),
  'lateral raise (band)': HevyExerciseTarget('band-lateral-raise'),
  'front raise (barbell)': HevyExerciseTarget('barbell-front-raise'),
  'front raise (band)': HevyExerciseTarget('band-front-raise'),
  'front raise (suspension)': HevyExerciseTarget('trx-front-raise'),
  'overhead plate raise': HevyExerciseTarget('overhead-plate-raise'),
  'chest supported reverse fly (dumbbell)': HevyExerciseTarget(
    'chest-supported-dumbbell-reverse-fly',
  ),
  'reverse fly single arm (cable)': HevyExerciseTarget(
    'single-arm-cable-rear-delt-fly',
  ),
  'band pullaparts': HevyExerciseTarget('band-pull-apart'),
  'chest supported y raise (dumbbell)': HevyExerciseTarget('incline-y-raise'),
  'standing y raise (cable)': HevyExerciseTarget('cable-y-raise'),
  'kettlebell around the world': HevyExerciseTarget(
    'kettlebell-around-the-world',
  ),
  'shoulder taps': HevyExerciseTarget('shoulder-taps'),
  'shrug (cable)': HevyExerciseTarget('cable-shrug'),
  'shrug (machine)': HevyExerciseTarget('machine-shrug'),
  'shrug (smith machine)': HevyExerciseTarget('smith-machine-shrug'),
  'upright row (cable)': HevyExerciseTarget('cable-upright-row'),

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
  'deadlift (dumbbell)': HevyExerciseTarget('dumbbell-deadlift'),
  'deadlift (smith machine)': HevyExerciseTarget('smith-machine-deadlift'),
  'deadlift (band)': HevyExerciseTarget('band-deadlift'),
  'deadlift (trap bar)': HevyExerciseTarget('trap-bar-deadlift-low-handles'),
  'straight leg deadlift': HevyExerciseTarget('stiff-leg-deadlift'),
  'romanian deadlift (smith machine)': HevyExerciseTarget(
    'smith-machine-romanian-deadlift',
  ),
  'single leg romanian deadlift (barbell)': HevyExerciseTarget(
    'single-leg-barbell-romanian-deadlift',
  ),
  'back extension (machine)': HevyExerciseTarget('back-extension-machine'),
  'bent over row (band)': HevyExerciseTarget('band-bent-over-row'),
  'bent over row (smith machine)': HevyExerciseTarget(
    'smith-machine-bent-over-row',
  ),
  'inverted row': HevyExerciseTarget('barbell-inverted-row'),
  'rack pull': HevyExerciseTarget('rack-pull-mid-thigh'),
  'single leg romanian deadlift (dumbbell)': HevyExerciseTarget(
    'single-leg-dumbbell-rdl',
  ),
  'front lever hold': HevyExerciseTarget('front-lever'),
  'meadows rows (barbell)': HevyExerciseTarget('meadows-row'),
  'seal row (barbell)': HevyExerciseTarget('seal-row'),
  'renegade row (dumbbell)': HevyExerciseTarget('renegade-row'),
  'low row (suspension)': HevyExerciseTarget('trx-inverted-row'),
  'iso-lateral high row (machine)': HevyExerciseTarget('machine-high-row'),
  'single arm cable row': HevyExerciseTarget('standing-single-arm-cable-row'),
  'seated cable row - bar grip': HevyExerciseTarget(
    'seated-cable-row-straight-bar',
  ),
  'lat pulldown (machine)': HevyExerciseTarget('machine-lat-pulldown'),
  'vertical traction (machine)': HevyExerciseTarget('machine-lat-pulldown'),
  'lat pulldown (band)': HevyExerciseTarget('band-lat-pulldown'),
  'kneeling pulldown (band)': HevyExerciseTarget('kneeling-band-pulldown'),
  'rope straight arm pulldown': HevyExerciseTarget(
    'straight-arm-pulldown-rope',
  ),
  'wide pull up': HevyExerciseTarget('pull-up-wide-grip'),
  'ring pull up': HevyExerciseTarget('ring-pull-up'),
  'sternum pull up (gironda)': HevyExerciseTarget('sternum-pull-up'),
  'scapular pull ups': HevyExerciseTarget('scapular-pull-up'),
  'chin up (assisted)': HevyExerciseTarget(
    'assisted-chin-up-machine-supinated',
    dropWeight: true,
  ),
  'muscle up': HevyExerciseTarget('bar-muscle-up'),
  'front lever raise': HevyExerciseTarget('front-lever-raise'),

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
  // Hevy's picture shows the EZ bar attachment.
  'triceps pressdown': HevyExerciseTarget('tricep-pushdown-ez-bar'),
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
  '21s bicep curl': HevyExerciseTarget('21s-bicep-curl'),
  'ez bar biceps curl': HevyExerciseTarget('ez-bar-curl'),
  'bicep curl (suspension)': HevyExerciseTarget('trx-bicep-curl'),
  'kettlebell curl': HevyExerciseTarget('kettlebell-curl'),
  'plate curl': HevyExerciseTarget('plate-curl'),
  'waiter curl (dumbbell)': HevyExerciseTarget('waiter-curl'),
  'overhead curl (cable)': HevyExerciseTarget('overhead-cable-curl'),
  'rope cable curl': HevyExerciseTarget('cable-hammer-curl'),
  'hammer curl (band)': HevyExerciseTarget('band-hammer-curl'),
  'cross body hammer curl': HevyExerciseTarget('cross-body-hammer-curl'),
  'pinwheel curl (dumbbell)': HevyExerciseTarget('cross-body-hammer-curl'),
  'seated incline hammer curl (dumbbell)': HevyExerciseTarget(
    'incline-dumbbell-hammer-curl',
  ),
  'reverse curl (cable)': HevyExerciseTarget('cable-reverse-curl'),
  'reverse grip concentration curl': HevyExerciseTarget(
    'reverse-grip-concentration-curl',
  ),
  'spider curl (barbell)': HevyExerciseTarget('barbell-spider-curl'),
  'zottman curl (dumbbell)': HevyExerciseTarget('zottman-curl'),
  'seated palms up wrist curl': HevyExerciseTarget('dumbbell-wrist-curl'),
  'seated wrist curl (barbell)': HevyExerciseTarget('wrist-curl-barbell'),
  'seated wrist extension (barbell)': HevyExerciseTarget('reverse-wrist-curl'),
  'triceps extension (cable)': HevyExerciseTarget('cable-triceps-extension'),
  'triceps extension (barbell)': HevyExerciseTarget(
    'overhead-barbell-triceps-extension',
  ),
  'triceps extension (suspension)': HevyExerciseTarget('trx-triceps-extension'),
  'single arm tricep extension (dumbbell)': HevyExerciseTarget(
    'single-arm-overhead-dumbbell-tricep',
  ),
  'wide-elbow triceps press (dumbbell)': HevyExerciseTarget('tate-press'),
  'jm press (barbell)': HevyExerciseTarget('jm-press'),
  'seated triceps press': HevyExerciseTarget('seated-dip-machine'),

  // ── Legs ──
  'squat (barbell)': HevyExerciseTarget('barbell-back-squat'),
  'full squat': HevyExerciseTarget('barbell-back-squat'),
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
  'calf press (machine)': HevyExerciseTarget('calf-press'),
  'standing cable glute kickbacks': HevyExerciseTarget('cable-glute-kickback'),
  'trap bar deadlift': HevyExerciseTarget('trap-bar-deadlift-low-handles'),
  'kettlebell swing': HevyExerciseTarget('kettlebell-swing'),
  'suitcase carry (dumbbell)': HevyExerciseTarget('suitcase-carry'),
  'box squat (barbell)': HevyExerciseTarget('box-squat'),
  'hack squat': HevyExerciseTarget('barbell-hack-squat'),
  'belt squat (machine)': HevyExerciseTarget('belt-squat'),
  'pendulum squat (machine)': HevyExerciseTarget('pendulum-squat'),
  'squat (machine)': HevyExerciseTarget('v-squat'),
  'squat (band)': HevyExerciseTarget('band-squat'),
  'squat (suspension)': HevyExerciseTarget('suspended-squat'),
  'sumo squat': HevyExerciseTarget('sumo-squat'),
  'sumo squat (barbell)': HevyExerciseTarget('barbell-sumo-squat'),
  'sumo squat (dumbbell)': HevyExerciseTarget('dumbbell-sumo-squat'),
  'sumo squat (kettlebell)': HevyExerciseTarget('kettlebell-sumo-squat'),
  'sissy squat (weighted)': HevyExerciseTarget('sissy-squat'),
  'lateral squat': HevyExerciseTarget('lateral-squat'),
  'assisted pistol squats': HevyExerciseTarget('assisted-pistol-squat'),
  'landmine squat and press': HevyExerciseTarget('landmine-squat-and-press'),
  'leg press horizontal (machine)': HevyExerciseTarget('horizontal-leg-press'),
  'single leg press (machine)': HevyExerciseTarget('single-leg-press'),
  'single leg extensions': HevyExerciseTarget('single-leg-extension'),
  'standing leg curls': HevyExerciseTarget('standing-single-leg-curl'),
  'bulgarian split squat (barbell)': HevyExerciseTarget(
    'bulgarian-split-squat',
  ),
  'split squat (dumbbell)': HevyExerciseTarget('dumbbell-split-squat'),
  // Without equipment in the name, Hevy means the bodyweight version.
  'lunge': HevyExerciseTarget('bodyweight-lunge'),
  'reverse lunge': HevyExerciseTarget('bodyweight-reverse-lunge'),
  'walking lunge': HevyExerciseTarget('bodyweight-walking-lunge'),
  'step up': HevyExerciseTarget('bodyweight-step-up'),
  'hip thrust': HevyExerciseTarget('bodyweight-hip-thrust'),
  'lunge (barbell)': HevyExerciseTarget('barbell-lunge'),
  'overhead dumbbell lunge': HevyExerciseTarget('overhead-dumbbell-lunge'),
  'curtsy lunge (dumbbell)': HevyExerciseTarget('dumbbell-curtsy-lunge'),
  'jumping lunge': HevyExerciseTarget('jumping-lunge'),
  'walking lunge (sandbag)': HevyExerciseTarget('sandbag-walking-lunge'),
  'frog jumps': HevyExerciseTarget('frog-jump'),
  'lateral box jump': HevyExerciseTarget('lateral-box-jump'),
  'glute bridge (barbell)': HevyExerciseTarget('barbell-glute-bridge'),
  'partial glute bridge (barbell)': HevyExerciseTarget('kas-glute-bridge'),
  'single leg hip thrust (dumbbell)': HevyExerciseTarget(
    'dumbbell-single-leg-hip-thrust',
  ),
  'frog pumps (dumbbell)': HevyExerciseTarget('dumbbell-frog-pump'),
  'glute kickback on floor': HevyExerciseTarget('donkey-kick'),
  'rear kick (machine)': HevyExerciseTarget('machine-glute-kickback'),
  'fire hydrants': HevyExerciseTarget('fire-hydrant'),
  'clamshell': HevyExerciseTarget('clamshell'),
  'lateral band walks': HevyExerciseTarget('lateral-band-walk'),
  'lateral leg raises': HevyExerciseTarget('standing-lateral-leg-raise'),
  'hip abduction (cable)': HevyExerciseTarget('standing-cable-hip-abduction'),
  'hip adduction (cable)': HevyExerciseTarget('standing-cable-hip-adduction'),
  'standing calf raise (barbell)': HevyExerciseTarget(
    'barbell-standing-calf-raise',
  ),
  'standing calf raise (dumbbell)': HevyExerciseTarget(
    'dumbbell-standing-calf-raise',
  ),
  'standing calf raise (machine)': HevyExerciseTarget(
    'machine-standing-calf-raise',
  ),
  'single leg standing calf raise (barbell)': HevyExerciseTarget(
    'barbell-single-leg-standing-calf-raise',
  ),
  'single leg standing calf raise (dumbbell)': HevyExerciseTarget(
    'dumbbell-single-leg-standing-calf-raise',
  ),
  'single leg standing calf raise (machine)': HevyExerciseTarget(
    'machine-single-leg-standing-calf-raise',
  ),

  // ── Full body ──
  'clean pull': HevyExerciseTarget('clean-pull'),
  'clean and press': HevyExerciseTarget('clean-and-press'),
  'deadlift high pull': HevyExerciseTarget('sumo-deadlift-high-pull'),
  'jump shrug': HevyExerciseTarget('jump-shrug'),
  'press under': HevyExerciseTarget('press-under'),
  'bear crawl': HevyExerciseTarget('bear-crawl'),
  'burpee broad jumps': HevyExerciseTarget('burpee-broad-jump'),
  'burpee over the bar': HevyExerciseTarget('burpee-over-the-bar'),
  'high knee skips': HevyExerciseTarget('high-knee-skips'),

  // ── Core ──
  'ab wheel': HevyExerciseTarget('ab-wheel-rollout'),
  'cable crunch': HevyExerciseTarget('cable-crunch'),
  'crunch (weighted)': HevyExerciseTarget('crunch'),
  'decline crunch (weighted)': HevyExerciseTarget('decline-crunch'),
  'crunch (machine)': HevyExerciseTarget('ab-crunch-machine'),
  'decline crunch': HevyExerciseTarget('decline-crunch'),
  'reverse crunch': HevyExerciseTarget('reverse-crunch'),
  'hanging leg raise': HevyExerciseTarget('hanging-leg-raise'),
  'plank': HevyExerciseTarget('plank'),
  'side plank': HevyExerciseTarget('side-plank'),
  'dead bug': HevyExerciseTarget('dead-bug'),
  'russian twist (weighted)': HevyExerciseTarget('dumbbell-russian-twist'),
  'ab scissors': HevyExerciseTarget('flutter-kicks'),
  'bicycle crunch raised legs': HevyExerciseTarget('bicycle-crunch'),
  'elbow to knee': HevyExerciseTarget('elbow-to-knee-crunch'),
  'oblique crunch': HevyExerciseTarget('oblique-crunch'),
  'heel taps': HevyExerciseTarget('heel-taps'),
  'toe touch': HevyExerciseTarget('lying-toe-touch'),
  'jackknife sit up': HevyExerciseTarget('v-up'),
  'jack knife (suspension)': HevyExerciseTarget('trx-jackknife'),
  'sit up (weighted)': HevyExerciseTarget('sit-up'),
  'lying knee raise': HevyExerciseTarget('lying-knee-raise'),
  'knee raise parallel bars': HevyExerciseTarget('hanging-knee-raise'),
  'leg raise parallel bars': HevyExerciseTarget('leg-raise-parallel-bars'),
  'dragonfly': HevyExerciseTarget('dragon-flag-raise'),
  'hollow rock': HevyExerciseTarget('hollow-rock'),
  'l-sit hold': HevyExerciseTarget('l-sit-floor'),
  'spiderman': HevyExerciseTarget('spiderman-plank'),
  'side bend': HevyExerciseTarget('45-degree-side-bend'),
  'torso rotation': HevyExerciseTarget('rotary-torso-machine'),
  'cable core pallof press': HevyExerciseTarget('pallof-press'),
  'cable twist (up to down)': HevyExerciseTarget('cable-woodchopper'),
  'cable twist (down to up)': HevyExerciseTarget('cable-reverse-woodchopper'),
  'landmine 180': HevyExerciseTarget('landmine-180'),
  'lying neck curls': HevyExerciseTarget('lying-neck-curl'),
  'lying neck curls (weighted)': HevyExerciseTarget('lying-neck-curl'),
  'lying neck extension': HevyExerciseTarget('lying-neck-extension'),
  'lying neck extension (weighted)': HevyExerciseTarget('lying-neck-extension'),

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
  'walking': HevyExerciseTarget('outdoor-walk'),
  'hiking': HevyExerciseTarget('hiking'),
  'spinning': HevyExerciseTarget('stationary-bike'),
  'recumbent bike': HevyExerciseTarget('recumbent-bike'),
  'stair machine (floors)': HevyExerciseTarget('stair-climber'),
  'stair machine (steps)': HevyExerciseTarget('stair-climber'),
  'aerobics': HevyExerciseTarget('aerobics'),
  'hiit': HevyExerciseTarget('hiit'),
  'boxing': HevyExerciseTarget('boxing'),
  'climbing': HevyExerciseTarget('climbing'),
  'skating': HevyExerciseTarget('skating'),
  'skiing': HevyExerciseTarget('skiing'),
  'snowboarding': HevyExerciseTarget('snowboarding'),
  'warm up': HevyExerciseTarget('warm-up'),
  'stretching': HevyExerciseTarget('stretching'),
  'yoga': HevyExerciseTarget('yoga'),
  'pilates': HevyExerciseTarget('pilates'),
  'downward dog': HevyExerciseTarget('downward-dog'),
};
