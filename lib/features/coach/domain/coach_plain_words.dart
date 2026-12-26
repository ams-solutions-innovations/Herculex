/// What Hercul's rules say on a card: one short line and one plain sentence.
/// The rule's own message, with its numbers and gym terms, waits behind "Why?".
library;

import 'package:herculex/app/router/routes.dart';

class CoachPlainWords {
  const CoachPlainWords(this.headline, this.body);

  final String headline;
  final String body;
}

const _easyAfterDrinks = 'Take it easy after last night';
const _mostlyWater = 'The extra weight is mostly water';
const _likelyWater = 'The extra weight is likely water';
const _dropIsWater = 'Most of that drop is water';

/// Keyed by rule id. A test holds this complete against hercul_rules.json.
const coachPlainWords = <String, CoachPlainWords>{
  // Tired or rested.
  'cns-deload-due': CoachPlainWords(
    'Make this an easy week',
    "You've trained much more than you usually do. Do about half your normal "
        'sets, then go back to normal.',
  ),
  'cns-high-today': CoachPlainWords(
    'Go lighter today',
    "You're still tired from your last workouts. Save the heavy lifts for "
        'next time.',
  ),
  'cns-fresh-go-heavy': CoachPlainWords(
    'Good day to lift heavy',
    "You're rested. Try for a personal best if you feel like it.",
  ),
  'regeneration-compromised-warning': CoachPlainWords(
    'Take it easy today',
    "Your body hasn't recovered yet. Stop each set while you could still do "
        'about three more reps, and go to bed early.',
  ),
  'regeneration-primed-pr-window': CoachPlainWords(
    'Good day for a personal best',
    "You're well rested. Add a little weight if it feels good.",
  ),
  'tonnage-spike-overreach': CoachPlainWords(
    "Don't add more next week",
    "You did much more than usual and you're tired. Keep it the same and let "
        'your body catch up.',
  ),
  'high-rpe-grinding-warning': CoachPlainWords(
    'Stop your sets a little earlier',
    'Your last workout was very hard. On big lifts, stop while you could '
        'still do one or two more reps.',
  ),
  'sleep-rpe-correlation': CoachPlainWords(
    'Bad sleep makes your workouts harder',
    'After a short night, expect the same weights to feel heavier.',
  ),

  // What gets trained.
  'rear-delts-neglected': CoachPlainWords(
    'Train the back of your shoulders',
    'You do far more for your chest. Evening that out helps keep your '
        'shoulders healthy.',
  ),
  'push-pull-imbalance': CoachPlainWords(
    'Do more pulling',
    'Most of your training is pushing. Add rows or pull-ups.',
  ),
  'legs-under-trained': CoachPlainWords(
    'Give your legs a workout',
    'They got much less than your chest this week.',
  ),
  'muscle-over-mrv': CoachPlainWords(
    'Your chest has had enough this week',
    "More sets won't help now. Let it rest.",
  ),
  'back-under-trained': CoachPlainWords(
    'Train your back more',
    'It got much less than your chest this week. Add rows or pull-ups.',
  ),
  'hamstrings-quads-imbalance': CoachPlainWords(
    'Train the back of your thighs',
    'They got much less than the front this week. Add leg curls.',
  ),
  'squat-abandoned': CoachPlainWords(
    "You haven't squatted in a while",
    'Put squats first in your next leg workout.',
  ),
  'training-lapsed': CoachPlainWords(
    'Time for a workout',
    "It's been a week or more. Don't make up for it, just do a normal one.",
  ),
  'consistency-strong': CoachPlainWords(
    'You train regularly',
    'A steady month matters more than any plan. Keep going.',
  ),

  // How your build changes a lift.
  'tall-squat-lowbar': CoachPlainWords(
    'A small squat change may help',
    'Tall lifters often do better with the bar lower on the back, or with '
        'raised heels. Try it for three weeks.',
  ),
  'tall-sumo-lagging-squat': CoachPlainWords(
    'Try a narrower deadlift stance',
    'With long legs it often works better than a wide one.',
  ),
  'tall-bench-long-arms': CoachPlainWords(
    'Look after your shoulders',
    'Long arms make the bench press harder on them. Train the back of your '
        'shoulders too.',
  ),
  'short-lifter-conventional-advantage': CoachPlainWords(
    'Your deadlift stance suits you',
    'Try a little more weight before you change how you stand.',
  ),
  'belt-core-weakness': CoachPlainWords(
    'Train your core',
    'You squat much more with a belt than without. Planks and the ab wheel '
        'help.',
  ),
  'ergo-long-femur-squat': CoachPlainWords(
    'A small squat change may help',
    'You have long thighs. Try the bar lower on your back, or raise your '
        'heels.',
  ),
  'ergo-long-arms-bench': CoachPlainWords(
    'Try a wider grip on the bench',
    'With long arms it can be easier on your shoulders.',
  ),

  // Food.
  'protein-under-target': CoachPlainWords(
    'Eat a bit more protein',
    "You've been under your target this week. One more portion a day covers "
        'it.',
  ),
  'cutting-but-eating-over': CoachPlainWords(
    "You're eating more than your plan",
    'That slows your weight loss down. Eat a little less, or change the '
        'target.',
  ),
  'bulking-under-eating': CoachPlainWords(
    'Eat a bit more',
    "You want to gain, but you're eating less than your target.",
  ),
  'nutrition-logging-lapsed': CoachPlainWords(
    'Log your food for a few days',
    "There isn't enough in your food log this week to say anything useful.",
  ),
  'protein-on-point': CoachPlainWords(
    'Protein is on track',
    "You're reaching your target this week. Keep going.",
  ),
  'calorie-lie-deficit': CoachPlainWords(
    'Some food may be missing from your log',
    'Your weight is going up while your log says you eat little. Oils, '
        'drinks and snacks are easy to miss.',
  ),
  'calorie-lie-surplus': CoachPlainWords(
    'You may need more food',
    'Your weight is going down even though you eat above your target.',
  ),
  'surplus-no-progress': CoachPlainWords(
    'More food, but no more strength',
    "Your squat hasn't moved in two weeks. Check your sleep and how much you "
        'train.',
  ),
  'deficit-progress': CoachPlainWords(
    'Stronger while eating less',
    "That's hard to do. Don't change anything.",
  ),
  'carbs-before-bed-strength-surge': CoachPlainWords(
    'Carbs in the evening seem to suit you',
    'You lifted more after eating them. Do the same before your next workout.',
  ),
  'lifting-down-low-evening-carbs': CoachPlainWords(
    'Eat more carbs at dinner',
    'You lifted less this week and had few carbs last night. Rice, potatoes '
        'or bread help.',
  ),
  'late-carbs-sleep-recovery-boost': CoachPlainWords(
    'Good food, good sleep',
    "You ate well last night, slept well and you're rested.",
  ),
  'low-water-lifting-fatigue': CoachPlainWords(
    'Drink more water',
    "You drank little yesterday and you've been lifting less. Have a big "
        'glass or two before training.',
  ),
  'hydration-optimal-performance': CoachPlainWords(
    'Drinking enough is helping',
    "You're lifting more. Keep going.",
  ),

  // Weight.
  'cut-stalled-three-weeks': CoachPlainWords(
    "Your weight isn't going down",
    'Weigh your portions for a week, or eat a little less.',
  ),
  'bulk-stalled-three-weeks': CoachPlainWords(
    "Your weight isn't going up",
    'Eat a little more each day and check again in two weeks.',
  ),
  'cut-too-fast': CoachPlainWords(
    "You're losing weight very fast",
    'That can cost you muscle. Eat a little more unless you have a reason to '
        'hurry.',
  ),
  'scale-up-late-carbs-glycogen-good': CoachPlainWords(
    _mostlyWater,
    'You ate a lot of carbs last night, and your muscles store them with '
    'water.',
  ),
  'scale-up-3d-carbs-refeed': CoachPlainWords(
    _mostlyWater,
    'You ate a lot of carbs, and your body stores them with water. It '
    'settles in a few days.',
  ),
  'scale-down-low-late-carbs': CoachPlainWords(
    _dropIsWater,
    'You ate few carbs last night. Some of it comes back when you eat '
    'normally.',
  ),
  'scale-up-creatine-intracellular-good': CoachPlainWords(
    _likelyWater,
    'Creatine does that when you start. Keep eating the same.',
  ),
  'scale-up-14d-creatine-saturated': CoachPlainWords(
    _likelyWater,
    'Creatine holds water in your muscles. Your food is on target, so '
    "don't change it.",
  ),
  'scale-down-creatine-missed-water-loss': CoachPlainWords(
    'Some of that drop is water',
    'You took creatine less often this week, so your muscles hold less water.',
  ),
  'scale-down-fasting-water-drop-expected': CoachPlainWords(
    _dropIsWater,
    "It's from your fast. Part of it comes back when you eat.",
  ),
  'fasting-refeed-scale-bounce': CoachPlainWords(
    _mostlyWater,
    "That's normal on the day after a fast.",
  ),
  'alcohol-yesterday-water-retention-cortisol': CoachPlainWords(
    _likelyWater,
    'It often happens after drinking, and goes away in a day or two.',
  ),
  'alcohol-yesterday-dehydration-scale-dip': CoachPlainWords(
    'Drink water before you train',
    "You lost water after last night's drinks. The lower weight isn't fat.",
  ),
  'high-sodium-scale-spike': CoachPlainWords(
    _likelyWater,
    'You ate a lot of salt yesterday. It goes away in a day or two.',
  ),
  'sleep-deprived-cortisol-water-retention': CoachPlainWords(
    _likelyWater,
    'A short night can do that. It goes away when you sleep well.',
  ),
  'recomp-weight-flat-strength-up': CoachPlainWords(
    'Same weight, more strength',
    'That often means more muscle and less fat.',
  ),
  'cut-strength-preserved-great': CoachPlainWords(
    'Losing weight, keeping your strength',
    "That's a good sign for your muscle. Don't change anything.",
  ),
  'cut-lifting-crash-glycogen-or-deficit': CoachPlainWords(
    "You're losing strength",
    "You're losing weight fast and lifting less. Eat more carbs around your "
        'workouts.',
  ),
  'bulk-weight-up-lifting-down': CoachPlainWords(
    'More weight, but less strength',
    "You're gaining but lifting less. Check your sleep and train a bit "
        'easier.',
  ),
  'water-retention-high-reassurance': CoachPlainWords(
    _mostlyWater,
    'Recent carbs, salt or creatine explain it. Stick to your plan.',
  ),
  'water-depletion-low-reassurance': CoachPlainWords(
    _dropIsWater,
    "You've fasted or eaten few carbs. Drink and eat before a hard workout.",
  ),

  // Creatine.
  'creatine-saturated-strength-up': CoachPlainWords(
    "You're getting stronger",
    'You take creatine regularly and it seems to help. Keep going.',
  ),
  'lifting-down-creatine-missed': CoachPlainWords(
    'Take your creatine every day',
    'You lifted less this week and skipped it most days.',
  ),
  'creatine-missed-yesterday': CoachPlainWords(
    'Take your creatine today',
    'You missed it yesterday. It works best when you take it every day.',
  ),
  'creatine-and-late-carbs-peak-pump': CoachPlainWords(
    'Good day for a hard workout',
    'You ate well last night, so you have the energy.',
  ),

  // Fasting.
  'lifting-down-fasted-training': CoachPlainWords(
    'Eat before you train hard',
    'You lifted less this week and had a long fast. Have a meal about an '
        'hour before heavy lifting.',
  ),
  'active-deep-fast-heavy-compound-warning': CoachPlainWords(
    'Eat first, or train light',
    "You haven't eaten for a long time and you're still tired from training.",
  ),
  'fasting-protein-compressed-window': CoachPlainWords(
    'Fit more protein into your meals',
    "With fewer hours to eat, you've been under your target.",
  ),
  'fasting-autophagy-recovery-great': CoachPlainWords(
    'Fasting is working for you',
    "You still get enough protein and you're not losing strength.",
  ),

  // Alcohol.
  'alcohol-yesterday-lifting-drop': CoachPlainWords(
    _easyAfterDrinks,
    "You had a few drinks and you've been lifting less. Drink water and "
    'train light.',
  ),
  'alcohol-yesterday-high-rpe': CoachPlainWords(
    _easyAfterDrinks,
    'Alcohol makes the same weights feel heavier. Stop each set a bit '
    'earlier today.',
  ),
  'alcohol-yesterday-regeneration-penalty': CoachPlainWords(
    _easyAfterDrinks,
    "Alcohol slows down recovery and you're still tired from training.",
  ),
  'alcohol-frequent-recovery-wrecked': CoachPlainWords(
    'Drink alcohol less often',
    'You had some on several days this week. It slows down recovery and '
        'muscle growth.',
  ),

  // Sleep.
  'sleep-deprived-lifting-drop': CoachPlainWords(
    'Go lighter today, sleep early tonight',
    "You slept little and you've been lifting less.",
  ),
  'sleep-optimal-strength-surge': CoachPlainWords(
    'Good sleep is paying off',
    "You slept well this week and you're lifting more.",
  ),
};

/// What a button that opens [path] says. A bare "Open" says nothing.
String coachRouteLabel(String path) => switch (path) {
  AppRoutes.cns => 'See training load',
  AppRoutes.recovery => 'See recovery',
  AppRoutes.sleep => 'See sleep',
  AppRoutes.fasting => 'See fasting',
  AppRoutes.supplements => 'See supplements',
  AppRoutes.measurements => 'See weight',
  AppRoutes.muscleVolume => 'See your muscles',
  AppRoutes.nutrientOverview => 'See nutrients',
  AppRoutes.exercises => 'See exercises',
  AppRoutes.insightsTrends => 'See trends',
  AppRoutes.herculInsights => 'See the details',
  _ => 'Open',
};

const _terms = <(String, String)>[
  (
    r'\bRPE\b',
    'RPE is how hard a set feels, from 1 to 10. At RPE 7 you could still do '
        'about three more reps.',
  ),
  (
    r'\bCNS\b',
    'CNS load is how tired your body is from recent heavy training.',
  ),
  (r'\bdeload\b', 'A deload is an easier week, so your body can recover.'),
  (
    r'\bregeneration score\b',
    'The regeneration score adds up your training, sleep and recovery. 100% '
        'is fully rested.',
  ),
  (
    r'\bglycogen\b',
    'Glycogen is the carbs your muscles store, together with water.',
  ),
  (
    r'\bcompounds?\b',
    'Compounds are big lifts such as squats, presses and rows.',
  ),
  (
    r'\bisolations?\b',
    'Isolations are small exercises for one muscle, such as curls.',
  ),
  (r'\btonnage\b', 'Tonnage is all the weight you lifted, added together.'),
  (r'\bdeficit\b', 'A deficit means eating less than your body uses.'),
  (r'\bsurplus\b', 'A surplus means eating more than your body uses.'),
];

/// Plain explanations of the gym terms that appear in [text].
List<String> coachTermsIn(String text) => [
  for (final (pattern, meaning) in _terms)
    if (RegExp(pattern, caseSensitive: false).hasMatch(text)) meaning,
];
