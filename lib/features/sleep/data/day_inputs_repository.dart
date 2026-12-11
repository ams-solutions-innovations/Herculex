import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/analytics/domain/training_snapshot.dart';
import 'package:herculex/features/fasting/data/fasting_repository.dart';
import 'package:herculex/features/health/data/cycle_repository.dart';
import 'package:herculex/features/nutrition/data/nutrition_repository.dart';
import 'package:herculex/features/nutrition/domain/alcohol_estimate.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/sleep/data/sleep_repository.dart';
import 'package:herculex/features/sleep/data/sleep_tags_repository.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';

/// How far before bed an entry or session can sit and still belong to the
/// night. It reaches back past the diary day's start for the usual bedtimes
/// and picks up what was eaten or done after midnight and filed on the next
/// diary day.
const _lookBack = Duration(hours: 18);

/// Movement patterns that count as heavy lower-body work.
const _lowerBodyPatterns = {'squat', 'hinge', 'lunge'};

const _dinnerSlots = {'dinner', 'snack'};

/// Builds the [DayInputs] of each night from what the app logged during the
/// day before it: training, food, fasting, steps, cycle phase and the
/// evening tags.
///
/// The night filed under `dateIso` N is the one that ends on morning N, so its
/// day is N − 1.
class DayInputsRepository {
  DayInputsRepository({
    required AppDatabase db,
    required NutritionRepository nutrition,
    required FastingRepository fasting,
    required SleepRepository sleep,
    required CycleRepository cycle,
    required SleepTagsRepository tags,
  }) : _db = db,
       _nutrition = nutrition,
       _fasting = fasting,
       _sleep = sleep,
       _cycle = cycle,
       _tags = tags;

  final AppDatabase _db;
  final NutritionRepository _nutrition;
  final FastingRepository _fasting;
  final SleepRepository _sleep;
  final CycleRepository _cycle;
  final SleepTagsRepository _tags;

  /// The inputs of every night in [nightIsos], by `dateIso`. [bedtimes] holds
  /// each night's bedtime, or the usual one when the night has not happened
  /// yet; without one the times of food and sessions cannot be compared to
  /// bed.
  Future<Map<String, DayInputs>> forNights(
    Iterable<String> nightIsos, {
    required Map<String, DateTime?> bedtimes,
  }) async {
    final nights = nightIsos.toSet().toList()..sort();
    if (nights.isEmpty) return const {};

    final days = {for (final n in nights) n: addIsoDays(n, -1)};
    final firstDay = days[nights.first]!;
    final from = parseIsoDay(addIsoDays(firstDay, -1));
    final until = parseIsoDay(addIsoDays(nights.last, 1));

    final entries = await _nutrition.entriesForDates({
      ...days.values,
      ...nights,
    });
    final fasts = await _fasting.sessionsStartedSince(from);
    final steps = await _sleep.stepsByDate(firstDay);
    final sessions = _sessionsOf(
      await TrainingSnapshot.load(_db, from: from, until: until),
    );
    final totals = <int, DailyTotals>{};

    final out = <String, DayInputs>{};
    for (final night in nights) {
      final dayIso = days[night]!;
      final bed = bedtimes[night];
      out[night] = DayInputs(
        nightIso: night,
        bedtime: bed,
        sessions: _sessionsFor(dayIso, bed, sessions),
        food: await _foodFor(dayIso, bed, entries, totals),
        fastingOvernight: _fastsOvernight(bed, fasts),
        steps: steps[dayIso],
        cyclePhase: await _cycle.predictPhaseFor(parseIsoDay(dayIso)),
        tags: _tags.tagsFor(night),
      );
    }
    return out;
  }

  // ── Training ─────────────────────────────────────────────────────────────

  List<_DatedSession> _sessionsOf(TrainingSnapshot snapshot) {
    final bySession = <int, List<ResolvedSet>>{};
    for (final s in snapshot.sets) {
      bySession.putIfAbsent(s.session.id, () => []).add(s);
    }
    return [
      for (final sets in bySession.values)
        _DatedSession(
          dayIso: formatIsoDay(sets.first.session.startedAt),
          summary: SessionSummary(
            start: sets.first.session.startedAt,
            end: _endOf(sets),
            sessionRpe: sets.first.session.sessionRpe,
            tonnageKg: sets.fold(0.0, (sum, s) => sum + s.tonnageKg),
            hardSets: sets
                .where(
                  (s) =>
                      (s.set.rpeX10 ?? 0) >=
                      SleepIntelligenceParams.hardSessionRpe * 10,
                )
                .length,
            lowerBodyCompoundSets: sets
                .where(
                  (s) =>
                      _lowerBodyPatterns.contains(s.exercise.movementPattern),
                )
                .length,
          ),
        ),
    ];
  }

  /// When the session ended: its end, else its last completed set, else its
  /// start. A session never closed and with no set times claims no lateness
  /// the log cannot show.
  DateTime _endOf(List<ResolvedSet> sets) {
    final session = sets.first.session;
    if (session.endedAt != null) return session.endedAt!;
    DateTime? last;
    for (final s in sets) {
      final at = s.set.completedAt;
      if (at != null && (last == null || at.isAfter(last))) last = at;
    }
    return last ?? session.startedAt;
  }

  /// The sessions started on [dayIso], plus any that ended in the hours before
  /// [bed] on another day (one that ran past midnight).
  List<SessionSummary> _sessionsFor(
    String dayIso,
    DateTime? bed,
    List<_DatedSession> all,
  ) => [
    for (final s in all)
      if (s.dayIso == dayIso || (bed != null && _within(s.summary.end, bed)))
        s.summary,
  ];

  // ── Food ─────────────────────────────────────────────────────────────────

  Future<FoodDaySummary?> _foodFor(
    String dayIso,
    DateTime? bed,
    List<FoodEntryData> all,
    Map<int, DailyTotals> totals,
  ) async {
    final entries = [
      for (final e in all)
        if (e.dateIso == dayIso ||
            (bed != null && e.eatenAt != null && _within(e.eatenAt!, bed)))
          e,
    ];
    if (entries.isEmpty) return null;

    final cutoff = bed?.subtract(
      const Duration(
        hours: SleepIntelligenceParams.caffeineCutoffHoursBeforeBed,
      ),
    );
    var kcal = 0.0;
    var sodium = 0.0;
    var alcohol = 0.0;
    var dinnerKcal = 0.0;
    var dinnerCarbs = 0.0;
    var dinnerFat = 0.0;
    var lateCaffeine = 0.0;
    DateTime? lastMeal;

    for (final e in entries) {
      final m = totals[e.id] ??= await _nutrition.macrosForEntry(e);
      kcal += m.kcal;
      sodium += m.sodiumMg;
      alcohol += estimateAlcoholGrams(
        microsJson: e.snapshotMicrosJson,
        name: e.snapshotName,
        kcal: m.kcal,
        proteinG: m.proteinG,
        carbsG: m.carbsG,
        fatG: m.fatG,
      );
      final inDinnerSlot = _dinnerSlots.contains(e.meal);
      if (inDinnerSlot) {
        dinnerKcal += m.kcal;
        dinnerCarbs += m.carbsG;
        dinnerFat += m.fatG;
      }

      final eaten = e.eatenAt;
      final caffeine = m.micros['caffeine'] ?? 0.0;
      if (eaten == null) {
        // Without an eating time only the slot says it was an evening meal.
        if (inDinnerSlot) lateCaffeine += caffeine;
      } else if (bed != null &&
          !eaten.isBefore(cutoff!) &&
          !eaten.isAfter(bed)) {
        lateCaffeine += caffeine;
      }
      if (eaten != null &&
          bed != null &&
          !eaten.isAfter(bed) &&
          (lastMeal == null || eaten.isAfter(lastMeal))) {
        lastMeal = eaten;
      }
    }

    return FoodDaySummary(
      kcal: kcal,
      dinnerKcal: dinnerKcal,
      dinnerCarbsG: dinnerCarbs,
      dinnerFatG: dinnerFat,
      sodiumMg: sodium,
      alcoholG: alcohol,
      lateCaffeineMg: lateCaffeine,
      lastMealAt: lastMeal,
    );
  }

  // ── Fasting ──────────────────────────────────────────────────────────────

  /// A fast is overnight when it began before bed and was still going after.
  /// One still running is taken to end at its target.
  bool _fastsOvernight(DateTime? bed, List<FastingSessionData> fasts) {
    if (bed == null) return false;
    return fasts.any((f) {
      final end =
          f.endedAt ?? f.startedAt.add(Duration(seconds: f.targetSeconds));
      return f.startedAt.isBefore(bed) && end.isAfter(bed);
    });
  }

  bool _within(DateTime t, DateTime bed) =>
      t.isAfter(bed.subtract(_lookBack)) && !t.isAfter(bed);
}

class _DatedSession {
  const _DatedSession({required this.dayIso, required this.summary});

  /// The day the session started.
  final String dayIso;
  final SessionSummary summary;
}
