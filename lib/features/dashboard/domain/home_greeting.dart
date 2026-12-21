import 'package:herculex/design_system/components/hx_doodle/hx_doodle_id.dart';
import 'package:herculex/design_system/components/hx_doodle/hx_readiness_pose.dart';
import 'package:intl/intl.dart';

/// Part of the day, by local time. Boundaries are inclusive at the start.
enum HomeBand { morning, midday, evening, night }

/// Where the card's action leads.
enum HomeGreetingTarget { workouts, nutrition, recovery, sleep, steps }

/// Plain values the card is written from. Everything optional may be unknown.
class HomeGreetingInput {
  const HomeGreetingInput({
    required this.now,
    this.firstName = '',
    this.sleepMinutes,
    this.readiness,
    this.plannedWorkout,
    this.workoutDone = false,
    this.kcalLeft,
    this.proteinLeftG,
  });

  final DateTime now;
  final String firstName;

  /// Last night, null when none.
  final int? sleepMinutes;

  /// 0..100, null when unknown. Out-of-range values are clamped.
  final num? readiness;

  /// Today's workout name, null when none is planned.
  final String? plannedWorkout;
  final bool workoutDone;

  /// May be negative.
  final num? kcalLeft;
  final num? proteinLeftG;
}

/// What the morning card says. One sentence, one figure at most (D6).
class HomeGreeting {
  const HomeGreeting({
    required this.band,
    required this.doodle,
    required this.kicker,
    required this.headline,
    required this.sentence,
    required this.actionLabel,
    required this.target,
    this.pose,
    this.chip,
  });

  final HomeBand band;
  final HxDoodleId doodle;

  /// Set only in the morning band with a readiness figure.
  final HxReadinessPose? pose;
  final String kicker;
  final String headline;
  final String sentence;
  final String? chip;
  final String actionLabel;
  final HomeGreetingTarget target;
}

HomeBand homeBandAt(DateTime now) {
  final m = now.hour * 60 + now.minute;
  if (m >= 21 * 60 + 30 || m < 4 * 60) return HomeBand.night;
  if (m < 12 * 60) return HomeBand.morning;
  if (m < 17 * 60) return HomeBand.midday;
  return HomeBand.evening;
}

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String _two(int n) => n.toString().padLeft(2, '0');

/// `7h 30`, or `7h` on the hour.
String homeSleepFigure(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${_two(m)}';
}

String _count(num n) => NumberFormat.decimalPattern('en_US').format(n.round());

HomeGreeting composeHomeGreeting(HomeGreetingInput input) {
  final now = input.now;
  final band = homeBandAt(now);
  final kicker =
      '${_weekdays[now.weekday - 1]} · ${_two(now.hour)}:${_two(now.minute)}';
  final name = input.firstName.trim();
  final planned = input.workoutDone ? null : input.plannedWorkout;
  final readiness = input.readiness == null || input.readiness!.isNaN
      ? null
      : input.readiness!.clamp(0, 100).round();
  final sleep = input.sleepMinutes;

  HomeGreeting build({
    required HxDoodleId doodle,
    required String headline,
    required String sentence,
    required String actionLabel,
    required HomeGreetingTarget target,
    HxReadinessPose? pose,
    String? chip,
  }) => HomeGreeting(
    band: band,
    doodle: doodle,
    pose: pose,
    kicker: kicker,
    headline: headline,
    sentence: sentence,
    chip: chip,
    actionLabel: actionLabel,
    target: target,
  );

  final isRestDay =
      planned == null && (band == HomeBand.morning || band == HomeBand.midday);
  if (isRestDay) {
    return build(
      doodle: HxDoodleId.coffee,
      headline: 'Rest day, well earned.',
      sentence: 'Walk, eat, sleep.',
      chip: readiness == null ? null : 'Recovery $readiness',
      actionLabel: 'See recovery',
      target: HomeGreetingTarget.recovery,
    );
  }

  switch (band) {
    case HomeBand.morning:
      final workout = planned ?? 'Training';
      final pose = readiness == null
          ? null
          : HxReadinessPose.fromScore(readiness);
      final slept = sleep == null ? null : homeSleepFigure(sleep);
      final chip = readiness == null ? null : 'Readiness $readiness';
      final greeting = name.isEmpty ? 'Good morning.' : 'Good morning, $name.';
      switch (pose) {
        case HxReadinessPose.rough:
          return build(
            doodle: pose!.doodle,
            pose: pose,
            headline: "Rough night. That's fine.",
            sentence: slept == null
                ? 'A walk and an early night beat a hard session.'
                : '$slept asleep, so a walk and an early night beat a hard session.',
            chip: chip,
            actionLabel: 'Swap to walk',
            target: HomeGreetingTarget.recovery,
          );
        case HxReadinessPose.okay:
          return build(
            doodle: pose!.doodle,
            pose: pose,
            headline: 'Morning. Take it easy.',
            sentence: slept == null
                ? 'Keep the plan and skip the extra set.'
                : 'Slept $slept, so keep the plan and skip the extra set.',
            chip: chip,
            actionLabel: 'See plan',
            target: HomeGreetingTarget.workouts,
          );
        case HxReadinessPose.good:
        case null:
          return build(
            doodle: HxDoodleId.wakeUp,
            pose: pose,
            headline: greeting,
            sentence: slept == null
                ? '$workout is on today.'
                : 'Slept $slept, and $workout is on.',
            chip: chip,
            actionLabel: 'Start $workout',
            target: HomeGreetingTarget.workouts,
          );
      }
    case HomeBand.midday:
      final kcal = input.kcalLeft;
      final protein = input.proteinLeftG;
      return build(
        doodle: HxDoodleId.meals,
        headline: 'Lunch time.',
        sentence: kcal == null
            ? 'Log what you eat and the day fills in.'
            : kcal <= 0
            ? 'You have eaten what the day asked for.'
            : '${_count(kcal)} kcal left, and protein is the one to chase.',
        chip: protein != null && protein.round() > 0
            ? '${_count(protein)} g protein to go'
            : null,
        actionLabel: 'Log lunch',
        target: HomeGreetingTarget.nutrition,
      );
    case HomeBand.evening:
      final headline = name.isEmpty ? 'Evening.' : 'Evening, $name.';
      if (planned != null) {
        return build(
          doodle: HxDoodleId.squatDay,
          headline: headline,
          sentence: '$planned is on for tonight.',
          actionLabel: 'Start $planned',
          target: HomeGreetingTarget.workouts,
        );
      }
      return build(
        doodle: HxDoodleId.steps,
        headline: headline,
        sentence: 'A short walk closes the day well.',
        actionLabel: 'Log food',
        target: HomeGreetingTarget.nutrition,
      );
    case HomeBand.night:
      return build(
        doodle: HxDoodleId.breathe,
        headline: 'Time to slow down.',
        sentence: sleep != null && sleep >= 420
            ? 'Bed by 23:30 keeps your run of good nights going.'
            : 'An early night is the best thing you can add.',
        actionLabel: 'Wind down',
        target: HomeGreetingTarget.sleep,
      );
  }
}
