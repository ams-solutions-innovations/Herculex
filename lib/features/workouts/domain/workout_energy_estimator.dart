import 'dart:convert';
import 'dart:math' as math;

import 'package:herculex/features/analytics/domain/training_snapshot.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/domain/set_type.dart';

class WorkoutHeartRate {
  final DateTime at;
  final double bpm;
  const WorkoutHeartRate(this.at, this.bpm);
}

/// Net energy above rest, within the recorded session only. The estimates and
/// conservative policy are documented in docs/workout-energy-estimation.md.
/// These are field estimates, not calorimetry or validated confidence bounds.
class WorkoutEnergyEstimate {
  /// Aerobic cost while sets are actually being performed.
  final double workKcal;

  /// Each set's recovery cost (oxygen debt, fast EPOC), repaid after it.
  final double recoveryKcal;

  /// Standing, re-racking and walking between sets, bounded per gap.
  final double activeRestKcal;
  final double workSeconds;
  final double restSeconds;
  final bool inferredTiming;
  final bool usedFallbackWeight;
  final bool usedHeartRate;

  const WorkoutEnergyEstimate({
    this.workKcal = 0,
    this.recoveryKcal = 0,
    this.activeRestKcal = 0,
    this.workSeconds = 0,
    this.restSeconds = 0,
    this.inferredTiming = false,
    this.usedFallbackWeight = false,
    this.usedHeartRate = false,
  });

  double get modelKcal => workKcal + recoveryKcal + activeRestKcal;

  /// A policy discount, then rounding DOWN to whole 5 kcal. No minimum burn.
  double get conservativeKcal => modelKcal * (usedFallbackWeight ? 0.8 : 0.9);
  int get activeKcal => (conservativeKcal / 5).floor() * 5;
}

abstract final class WorkoutEnergyEstimator {
  /// Recovery cost of one resistance set, in MET-minutes per work MET. With
  /// [_activeRestMet] it was fitted to João et al. 2021 (see the calibration
  /// test): eight machine exercises, 2×15 / 3×10 / 6×5, 120 s rests.
  static const _setRecoveryMetMinutes = 0.55;

  /// Short sets owe less: 3 s of work is not a full set's oxygen debt.
  static const _setRecoverySaturationSeconds = 10.0;

  /// Fast EPOC component between sets (time constant, seconds).
  static const _recoveryTauSeconds = 45.0;

  /// Gross MET between sets: standing, loading plates, walking to the next
  /// station, with heart rate and ventilation still raised.
  static const _activeRestMet = 2.0;

  /// Past this, a gap is a break rather than rest between sets.
  static const _activeRestCapSeconds = 300.0;

  static bool validWeight(double? kg) =>
      kg != null && kg.isFinite && kg >= 25 && kg <= 350;

  /// Alternative RMR predictors, not stacked demographic multipliers. BF is
  /// optional and never inferred from appearance, BMI, or biological sex.
  static double restingKcalPerMinute({
    required double weightKg,
    Profile? profile,
    double? bodyFatPercent,
  }) {
    double daily;
    if (bodyFatPercent != null &&
        bodyFatPercent.isFinite &&
        bodyFatPercent >= 3 &&
        bodyFatPercent <= 65) {
      daily = 19.7 * weightKg * (1 - bodyFatPercent / 100) + 413;
    } else if (profile?.sex != null &&
        profile?.ageYears != null &&
        profile!.ageYears! >= 18 &&
        profile.ageYears! <= 100 &&
        profile.heightCm != null &&
        profile.heightCm!.isFinite &&
        profile.heightCm! >= 120 &&
        profile.heightCm! <= 230) {
      daily =
          10 * weightKg +
          6.25 * profile.heightCm! -
          5 * profile.ageYears! +
          (profile.sex == BiologicalSex.male ? 5 : -161);
    } else {
      daily = 15.1 * weightKg + 371;
    }
    return daily.clamp(600, 5000) / 1440;
  }

  static WorkoutEnergyEstimate estimate({
    required TrainingSnapshot snapshot,
    required int sessionId,
    required DateTime startedAt,
    required DateTime endedAt,
    Profile? profile,
    double? userWeightKg,
    double? bodyFatPercent,
    List<WorkoutHeartRate> heartRates = const [],
  }) {
    final elapsed = endedAt.difference(startedAt).inMilliseconds / 1000;
    if (elapsed <= 0) return const WorkoutEnergyEstimate();
    final sets = snapshot.sets
        .where((s) => s.session.id == sessionId && s.set.isCompleted)
        .toList();
    if (sets.isEmpty) {
      return WorkoutEnergyEstimate(restSeconds: elapsed);
    }
    final suppliedWeight = userWeightKg ?? profile?.weightKg;
    final fallbackWeight = !validWeight(suppliedWeight);
    // Missing mass must not silently invent a 75 kg athlete.
    final weight = fallbackWeight ? 60.0 : suppliedWeight!;
    final restRate = restingKcalPerMinute(
      weightKg: weight,
      profile: profile,
      bodyFatPercent: bodyFatPercent,
    );
    // Sets all dated at the session's own end were filled in afterwards (a
    // logged or imported workout): those times say nothing about the order.
    // The same goes for a set ticked once the workout was over.
    final datedAfterwards =
        sets.any(_tickedAfterwards) ||
        sets.length > 1 &&
            sets.every((s) => s.set.completedAt == s.session.endedAt);
    final inferred =
        datedAfterwards || sets.any((s) => s.set.completedAt == null);
    sets.sort((a, b) {
      if (!inferred) return a.set.completedAt!.compareTo(b.set.completedAt!);
      final byExercise = a.workoutExercise.orderIndex.compareTo(
        b.workoutExercise.orderIndex,
      );
      return byExercise != 0
          ? byExercise
          : a.set.setIndex.compareTo(b.set.setIndex);
    });

    final durations = [for (final s in sets) _workSeconds(s, weight)];
    final totalWork = durations.fold(0.0, (a, b) => a + b);
    final scale = inferred && totalWork > elapsed ? elapsed / totalWork : 1.0;
    final availableRest = math.max(0.0, elapsed - totalWork * scale);
    final inferredRest = availableRest / sets.length;
    var cursor = 0.0;
    var workKcal = 0.0;
    var recoveryKcal = 0.0;
    var activeRestKcal = 0.0;
    var workSeconds = 0.0;
    var usedHeartRate = false;
    // Recovery cost owed by finished sets and not yet repaid. It decays with
    // time whether the lifter rests or starts the next set, so a short rest
    // defers the debt instead of erasing it. Whatever is left when the session
    // ends is post-session EPOC and is not counted.
    var debt = 0.0;
    var anySet = false;
    var gapCredited = 0.0;
    final activeRestRate = math.max(
      0.0,
      _activeRestMet * 3.5 * weight / 200 - restRate,
    );

    void repay(double seconds) {
      if (seconds <= 0 || debt <= 0) return;
      final paid = debt * (1 - math.exp(-seconds / _recoveryTauSeconds));
      recoveryKcal += paid;
      debt -= paid;
    }

    // Time between sets. Only the first few minutes of each gap count, so
    // leaving the logger open adds no indefinite burn.
    void rest(double seconds) {
      if (seconds <= 0) return;
      repay(seconds);
      if (!anySet) return;
      final credited = math.min(
        seconds,
        math.max(0.0, _activeRestCapSeconds - gapCredited),
      );
      activeRestKcal += activeRestRate * credited / 60;
      gapCredited += credited;
    }

    // Integrate one timeline. Work intervals cannot overlap.
    for (var i = 0; i < sets.length; i++) {
      final s = sets[i];
      final intended = durations[i] * scale;
      if (intended <= 0) continue;
      double start;
      double end;
      if (inferred) {
        start = cursor;
        end = math.min(elapsed, start + intended);
      } else {
        end = s.set.completedAt!.difference(startedAt).inMilliseconds / 1000;
        if (end <= 0 || end > elapsed) continue;
        start = math.max(cursor, end - intended);
        if (start >= end) continue;
      }
      rest(start - cursor);
      final seconds = end - start;
      final met = _workMet(s, weight, seconds);
      // Standard MET is an absolute oxygen-cost proxy. Subtract the person's
      // estimated rest; do not multiply standard MET by a corrected RMR again.
      var netRate = math.max(0.0, met * 3.5 * weight / 200 - restRate);
      final cardioName = '${s.exercise.slug ?? ''} ${s.exercise.name}'
          .toLowerCase();
      final hrSupported =
          cardioName.contains('run') ||
          cardioName.contains('treadmill') ||
          cardioName.contains('bike') ||
          cardioName.contains('cycl');
      if (_isCardio(s) && hrSupported && seconds >= 120) {
        final hrRate = _cardioHeartRate(
          samples: heartRates,
          start: startedAt.add(Duration(milliseconds: (start * 1000).round())),
          end: startedAt.add(Duration(milliseconds: (end * 1000).round())),
          profile: profile,
          weight: weight,
          restRate: restRate,
        );
        if (hrRate != null) {
          // Population HR equations only inform sustained aerobic work. Keep
          // their contribution small and bounded in the absence of calibration.
          netRate = (0.8 * netRate + 0.2 * hrRate).clamp(
            netRate * 0.85,
            netRate * 1.1,
          );
          usedHeartRate = true;
        }
      }
      var energy = netRate * seconds / 60;
      final console = s.set.calories;
      if (s.metric.has(SetField.calories) && console != null && console > 0) {
        // Console kcal may be gross, miscalibrated, or cumulative. Never add
        // them on top of this interval or let them exceed its plausible cost.
        energy = math.min(
          energy,
          math.max(0.0, console * 0.8 - restRate * seconds / 60),
        );
      }
      repay(seconds);
      workKcal += energy;
      workSeconds += seconds;
      debt += _recoveryDebt(s, met, energy * 60 / seconds, seconds, weight);
      anySet = true;
      gapCredited = 0;
      cursor = end;
      if (inferred) {
        // Planned rest is only a bounded fallback when completion stamps are
        // unavailable. It is never interpreted as active exercise.
        final planned = math.min(
          inferredRest,
          (s.workoutExercise.targetRestSeconds ?? s.exercise.defaultRestSeconds)
              .clamp(0, 600)
              .toDouble(),
        );
        final next = math.min(elapsed, cursor + planned);
        rest(next - cursor);
        cursor = next;
      }
    }
    rest(elapsed - cursor);
    return WorkoutEnergyEstimate(
      workKcal: workKcal,
      recoveryKcal: recoveryKcal,
      activeRestKcal: activeRestKcal,
      workSeconds: workSeconds,
      restSeconds: math.max(0, elapsed - workSeconds),
      inferredTiming:
          inferred || sets.any((s) => s.set.durationSeconds == null),
      usedFallbackWeight: fallbackWeight,
      usedHeartRate: usedHeartRate,
    );
  }

  /// What a set costs after it ends. A lifting set is largely anaerobic: the
  /// oxygen uptake peaks in the rest that follows, and that recovery costs at
  /// least as much as the set's own aerobic work (Scott 2011). It depends
  /// mostly on the exercise, not on how long the set took, so it saturates
  /// with duration. Steady cardio only owes its onset oxygen deficit.
  static double _recoveryDebt(
    ResolvedSet s,
    double met,
    double netRate,
    double seconds,
    double weight,
  ) {
    if (_isCardio(s) || s.exercise.category == 'mobility') {
      return netRate * 0.5;
    }
    return _setRecoveryMetMinutes *
        met *
        3.5 *
        weight /
        200 *
        (1 - math.exp(-seconds / _setRecoverySaturationSeconds));
  }

  static bool _isCardio(ResolvedSet s) => s.exercise.category == 'cardio';

  static bool _tickedAfterwards(ResolvedSet s) {
    final end = s.session.endedAt;
    return end != null && (s.set.completedAt?.isAfter(end) ?? false);
  }

  static double _workSeconds(ResolvedSet s, double weight) {
    final duration = s.set.durationSeconds;
    if (s.metric.has(SetField.duration) && duration != null && duration > 0) {
      return duration.clamp(1, 14400).toDouble();
    }
    if (s.metric.isRepBased) {
      final reps = s.countedReps.clamp(0, 1000);
      var tempo = s.setType == SetType.negatives ? 4.0 : 3.0;
      if (s.setType == SetType.partials) tempo = 1.5;
      if (s.setType == SetType.pause && s.set.setTypeMetaJson != null) {
        try {
          final meta = jsonDecode(s.set.setTypeMetaJson!) as Map;
          final pause = meta['pauseSeconds'];
          if (pause is num && pause.isFinite) tempo += pause.clamp(0, 10);
        } catch (_) {
          // Old or invalid metadata does not create extra work.
        }
      }
      return reps * tempo;
    }
    final distance = s.set.distanceM;
    if (s.metric.has(SetField.distance) &&
        distance != null &&
        distance.isFinite &&
        distance > 0) {
      final name = '${s.exercise.slug} ${s.exercise.name}'.toLowerCase();
      final speed = name.contains('cycl') || name.contains('bike')
          ? 4.4
          : name.contains('run')
          ? 2.2
          : 1.0;
      return (distance / speed).clamp(0, 14400);
    }
    if (s.metric.has(SetField.calories) && (s.set.calories ?? 0) > 0) {
      return (s.set.calories! / (5 * 3.5 * weight / 200) * 60).clamp(0, 14400);
    }
    // No observed reps, duration, distance or console output: no invented set.
    return 0;
  }

  static double _workMet(ResolvedSet s, double weight, double seconds) {
    final name = '${s.exercise.slug ?? ''} ${s.exercise.name}'.toLowerCase();
    if (_isCardio(s)) {
      final distance = s.set.distanceM;
      if (distance != null &&
          distance.isFinite &&
          distance > 0 &&
          s.set.durationSeconds != null &&
          s.set.durationSeconds! > 0 &&
          seconds > 0 &&
          (name.contains('run') ||
              name.contains('walk') ||
              name.contains('treadmill'))) {
        final metresPerMinute = distance / s.set.durationSeconds! * 60;
        final walking = name.contains('walk');
        return (1 + (walking ? 0.1 : 0.2) * metresPerMinute / 3.5).clamp(2, 18);
      }
      if (name.contains('run')) return 8.5;
      if (name.contains('walk')) return 3.8;
      if (name.contains('row')) return 5.0;
      if (name.contains('ellipt')) return 5.0;
      if (name.contains('stair')) return 6.8;
      return 5.8;
    }
    if (s.exercise.category == 'mobility') return 2.3;
    if (name.contains('kettlebell') && name.contains('swing')) return 9.8;
    if (name.contains('burpee') || name.contains('thruster')) return 7.5;
    if (s.exercise.force == 'static' || name.contains('plank')) return 2.8;
    final lower =
        const {
          'squat',
          'hinge',
          'lunge',
          'carry',
        }.contains(s.exercise.movementPattern) ||
        const {
          'Quads',
          'Glutes',
          'Hamstrings',
        }.contains(s.exercise.primaryMuscle);
    var met = s.exercise.mechanics == 'isolation' ? 3.5 : (lower ? 6.0 : 5.0);
    // A modest load correction; machine stack kg is not mechanical work and
    // neither height nor an assumed ROM can turn it into measured joules.
    final effective = s.effectiveKg;
    if (effective.isFinite && effective >= 0) {
      met += (effective / weight).clamp(0, 2) * 0.5;
    }
    final rpe = s.set.rpeX10;
    if (rpe != null && rpe >= 10 && rpe <= 100) {
      met *= (1 + (rpe / 10 - 8) * 0.025).clamp(0.85, 1.05);
    }
    if (s.set.isWarmup) met *= 0.85;
    return met;
  }

  static double? _cardioHeartRate({
    required List<WorkoutHeartRate> samples,
    required DateTime start,
    required DateTime end,
    required Profile? profile,
    required double weight,
    required double restRate,
  }) {
    final age = profile?.ageYears;
    // Keytel's development population: 18–45 y, 47–120 kg; cycling/running.
    if (age == null ||
        age < 18 ||
        age > 45 ||
        profile?.sex == null ||
        weight < 47 ||
        weight > 120) {
      return null;
    }
    final maxHr = math.min(205, 208 - 0.7 * age + 5);
    // Ten-second bins prevent duplicates or two sources multiplying coverage.
    final bins = <int, List<double>>{};
    for (final sample in samples) {
      if (sample.at.isBefore(start) ||
          !sample.at.isBefore(end) ||
          !sample.bpm.isFinite ||
          sample.bpm < 90 ||
          sample.bpm > maxHr) {
        continue;
      }
      final bin = sample.at.difference(start).inSeconds ~/ 10;
      bins.putIfAbsent(bin, () => []).add(sample.bpm);
    }
    final seconds = end.difference(start).inMilliseconds / 1000;
    if (bins.length < 6 || bins.length * 10 / seconds < 0.6) return null;
    final hr =
        bins.values.fold(0.0, (sum, values) {
          values.sort();
          return sum + values[values.length ~/ 2];
        }) /
        bins.length;
    final gross = profile!.sex == BiologicalSex.male
        ? (-55.0969 + 0.6309 * hr + 0.1988 * weight + 0.2017 * age) / 4.184
        : (-20.4022 + 0.4472 * hr - 0.1263 * weight + 0.074 * age) / 4.184;
    return math.max(0, gross - restRate);
  }
}
