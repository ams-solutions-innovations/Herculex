import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/programs/domain/program_csv.dart';
import 'package:herculex/features/programs/domain/slot_role.dart';

/// The "Exercise wave X of Y · Weeks A–B" indicator shown alongside "Week N
/// of M" (D-05). Immutable result of [WaveLabel.compute].
class WaveLabelInfo {
  /// 1-based index of the wave containing the viewed week.
  final int waveIndex;

  /// Total number of contiguous waves the block has.
  final int waveCount;

  /// 0-based first week index of the wave containing the viewed week.
  final int waveStartWeek;

  /// 0-based last week index of the wave containing the viewed week.
  final int waveEndWeek;

  const WaveLabelInfo({
    required this.waveIndex,
    required this.waveCount,
    required this.waveStartWeek,
    required this.waveEndWeek,
  });

  /// Exact copy per 19-UI-SPEC.md's Copywriting Contract, e.g.
  /// "Exercise wave 2 of 4 · Weeks 3–4".
  String get label =>
      'Exercise wave $waveIndex of $waveCount · '
      'Weeks ${waveStartWeek + 1}–${waveEndWeek + 1}';
}

/// One block-wide wave: a run of weeks in which no slot swaps its exercise.
class WaveSegment {
  const WaveSegment({
    required this.index,
    required this.startWeek,
    required this.endWeek,
  });

  /// 1-based position among the block's waves.
  final int index;

  /// 0-based first and last week index (inclusive).
  final int startWeek;
  final int endWeek;

  int get weekCount => endWeek - startWeek + 1;

  bool contains(int weekIndex) =>
      weekIndex >= startWeek && weekIndex <= endWeek;

  /// "Weeks 1–3", or "Week 4" for a single week.
  String get weeksLabel => startWeek == endWeek
      ? 'Week ${startWeek + 1}'
      : 'Weeks ${startWeek + 1}–${endWeek + 1}';

  @override
  bool operator ==(Object other) =>
      other is WaveSegment &&
      other.index == index &&
      other.startWeek == startWeek &&
      other.endWeek == endWeek;

  @override
  int get hashCode => Object.hash(index, startWeek, endWeek);

  @override
  String toString() => 'WaveSegment($index, $startWeek–$endWeek)';
}

/// Splits a whole block into exercise waves.
///
/// [WaveLabel] follows one anchor slot; this looks at every slot, so a wave
/// ends as soon as *any* slot rotates. That is the unit the plan view shows,
/// and it uses the same "contiguous equal exercise" definition as
/// [WaveLabel] and `replaceProgramExerciseSlot`.
abstract final class WaveSegments {
  /// [exerciseIdByWeekBySlot] maps slot id → (0-based week → exercise id).
  /// Weeks a slot has no entry for are ignored for that slot, so a
  /// partly-materialized slot does not invent boundaries. With no rotation
  /// anywhere the result is a single segment covering every week.
  static List<WaveSegment> compute({
    required int totalWeeks,
    required Map<int, Map<int, int?>> exerciseIdByWeekBySlot,
  }) {
    if (totalWeeks <= 0) return const [];
    final starts = <int>[0];
    for (var week = 1; week < totalWeeks; week++) {
      final changed = exerciseIdByWeekBySlot.values.any((byWeek) {
        final previous = byWeek[week - 1];
        final current = byWeek[week];
        return previous != null && current != null && previous != current;
      });
      if (changed) starts.add(week);
    }
    return [
      for (var i = 0; i < starts.length; i++)
        WaveSegment(
          index: i + 1,
          startWeek: starts[i],
          endWeek: i + 1 < starts.length ? starts[i + 1] - 1 : totalWeeks - 1,
        ),
    ];
  }

  /// Splits a preset or imported [ProgramCsvDocument] into contiguous waves
  /// where every day and exercise assignment stays constant. A new wave
  /// begins whenever any exercise or day lineup changes from the prior week.
  static List<WaveSegment> fromCsvDocument(ProgramCsvDocument doc) {
    if (doc.weeks <= 0 || doc.rows.isEmpty) return const [];

    final byWeek = <int, List<(int, String, String)>>{};
    for (final row in doc.rows) {
      byWeek.putIfAbsent(row.weekIndex, () => []).add((
        row.dayOfWeek,
        row.dayName.trim().toLowerCase(),
        row.exerciseName.trim().toLowerCase(),
      ));
    }

    bool sameWeek(List<(int, String, String)> a, List<(int, String, String)> b) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return false;
      }
      return true;
    }

    final starts = <int>[0];
    for (var week = 1; week < doc.weeks; week++) {
      final prev = byWeek[week - 1] ?? const [];
      final curr = byWeek[week] ?? const [];
      if (!sameWeek(prev, curr)) starts.add(week);
    }

    return [
      for (var i = 0; i < starts.length; i++)
        WaveSegment(
          index: i + 1,
          startWeek: starts[i],
          endWeek: i + 1 < starts.length ? starts[i + 1] - 1 : doc.weeks - 1,
        ),
    ];
  }

  /// Builds preview filter segments for [ProgramPreviewView] without confusing
  /// weekly rotations or A/B alternating weeks with multi-week waves:
  ///
  /// - **No rotation** (all weeks share the same exercises): returns 1 segment
  ///   so the preview shows a single sample week with no filter chips.
  /// - **Multi-week waves** (contiguous blocks of 2+ identical weeks, e.g.
  ///   3-week or 6-week rotations): labels segments `Wave 1`, `Wave 2`, …
  /// - **Repeating A/B (or A/B/C) cycle** (e.g. odd/even week alternation like
  ///   RDL / Block Pull): deduplicates into `Week A`, `Week B`, … instead of
  ///   emitting 12 redundant chips.
  /// - **Per-week changes** (each week differs): labels them `Week 1`,
  ///   `Week 2`, … (or `Weeks 7–9` for multi-week runs) without calling
  ///   single weeks "Wave".
  static List<PreviewWeekSegment> previewSegmentsForCsv(ProgramCsvDocument doc) {
    if (doc.weeks <= 0 || doc.rows.isEmpty) return const [];

    String signatureForWeek(int weekIndex) {
      final entries = [
        for (final r in doc.rows)
          if (r.weekIndex == weekIndex)
            '${r.dayOfWeek}|${r.dayName.trim().toLowerCase()}|${r.exerciseName.trim().toLowerCase()}',
      ];
      return entries.join(';;');
    }

    final signatures = [
      for (var w = 0; w < doc.weeks; w++) signatureForWeek(w),
    ];

    // Group contiguous identical weeks first.
    final contiguous = <({int start, int end, String sig})>[];
    var runStart = 0;
    for (var w = 1; w < doc.weeks; w++) {
      if (signatures[w] != signatures[w - 1]) {
        contiguous.add((
          start: runStart,
          end: w - 1,
          sig: signatures[runStart],
        ));
        runStart = w;
      }
    }
    contiguous.add((
      start: runStart,
      end: doc.weeks - 1,
      sig: signatures[runStart],
    ));

    // 1. Linear / no exercise rotation at all.
    if (contiguous.length == 1) {
      return [
        PreviewWeekSegment(
          title: 'Sample Week',
          subtitle: contiguous.first.end == 0
              ? 'Week 1'
              : 'Weeks 1–${contiguous.first.end + 1}',
          weekIndices: [for (var w = 0; w < doc.weeks; w++) w],
          isWave: false,
        ),
      ];
    }

    // 2. Pure multi-week waves (every contiguous block spans 2+ weeks).
    final allMultiWeek = contiguous.every((c) => c.end > c.start);
    if (allMultiWeek) {
      return [
        for (var i = 0; i < contiguous.length; i++)
          PreviewWeekSegment(
            title: 'Wave ${i + 1}',
            subtitle: 'Weeks ${contiguous[i].start + 1}–${contiguous[i].end + 1}',
            weekIndices: [
              for (var w = contiguous[i].start; w <= contiguous[i].end; w++) w,
            ],
            isWave: true,
          ),
      ];
    }

    // 3. Repeating cycle across non-contiguous weeks (e.g. A/B/A/B...):
    // deduplicate by week signature when there are clearly fewer unique
    // templates than contiguous runs.
    final bySig = <String, List<int>>{};
    for (var w = 0; w < doc.weeks; w++) {
      bySig.putIfAbsent(signatures[w], () => []).add(w);
    }
    if (bySig.length <= 4 && bySig.length < contiguous.length) {
      final entries = bySig.entries.toList();
      return [
        for (var i = 0; i < entries.length; i++)
          PreviewWeekSegment(
            title: 'Week ${String.fromCharCode(65 + i)}',
            subtitle: _formatWeekList(entries[i].value),
            weekIndices: entries[i].value,
            isWave: false,
          ),
      ];
    }

    // 4. Per-week variations (optionally mixed with multi-week stretches).
    return [
      for (final seg in contiguous)
        PreviewWeekSegment(
          title: seg.start == seg.end
              ? 'Week ${seg.start + 1}'
              : 'Weeks ${seg.start + 1}–${seg.end + 1}',
          subtitle: seg.start == seg.end ? null : 'Sample week',
          weekIndices: [for (var w = seg.start; w <= seg.end; w++) w],
          isWave: false,
        ),
    ];
  }

  static String _formatWeekList(List<int> weeks) {
    final labels = [for (final w in weeks) '${w + 1}'];
    if (labels.length <= 3) return 'Weeks ${labels.join(', ')}';
    return 'Weeks ${labels.take(3).join(', ')}…';
  }
}

/// One selectable week or wave slice shown in [ProgramPreviewView].
class PreviewWeekSegment {
  final String title;
  final String? subtitle;
  final List<int> weekIndices;
  final bool isWave;

  const PreviewWeekSegment({
    required this.title,
    required this.subtitle,
    required this.weekIndices,
    required this.isWave,
  });

  int get representativeWeekIndex => weekIndices.first;
  bool contains(int weekIndex) => weekIndices.contains(weekIndex);
}

/// Pure, in-memory domain functions for D-05's wave indicator. Neither
/// function touches drift or Riverpod — callers read the already-fetched
/// rows and pass plain data structures in.
abstract final class WaveLabel {
  /// Computes the wave containing [currentWeekIndex], anchored on one slot's
  /// per-week exercise assignment ([exerciseIdByWeek]).
  ///
  /// Returns `null` when [currentWeekIndex] is out of `0..totalWeeks-1`, or
  /// when [exerciseIdByWeek] has no resolved entry for [currentWeekIndex]
  /// (an unresolved/never-materialized week).
  static WaveLabelInfo? compute({
    required int totalWeeks,
    required int currentWeekIndex,
    required Map<int, int?> exerciseIdByWeek,
  }) {
    if (currentWeekIndex < 0 || currentWeekIndex >= totalWeeks) return null;
    final activeExerciseId = exerciseIdByWeek[currentWeekIndex];
    if (activeExerciseId == null) return null;

    // Wave-boundary walk around the viewed week, mirroring
    // programs_repository.dart's replaceProgramExerciseSlot walk — but this
    // map's keys are always in-range 0..totalWeeks-1, so out-of-range reads
    // are guarded explicitly rather than relying on a Map miss.
    var waveStart = currentWeekIndex;
    while (waveStart - 1 >= 0 &&
        exerciseIdByWeek[waveStart - 1] == activeExerciseId) {
      waveStart--;
    }
    var waveEnd = currentWeekIndex;
    while (waveEnd + 1 < totalWeeks &&
        exerciseIdByWeek[waveEnd + 1] == activeExerciseId) {
      waveEnd++;
    }

    // Total wave count: segment the entire 0..totalWeeks-1 range into
    // contiguous runs of equal exerciseIdByWeek values, then find which
    // 1-based run index contains currentWeekIndex.
    var waveCount = 0;
    var waveIndexForCurrent = 0;
    var w = 0;
    while (w < totalWeeks) {
      final runExerciseId = exerciseIdByWeek[w];
      var runEnd = w;
      while (runEnd + 1 < totalWeeks &&
          exerciseIdByWeek[runEnd + 1] == runExerciseId) {
        runEnd++;
      }
      waveCount++;
      if (currentWeekIndex >= w && currentWeekIndex <= runEnd) {
        waveIndexForCurrent = waveCount;
      }
      w = runEnd + 1;
    }

    return WaveLabelInfo(
      waveIndex: waveIndexForCurrent,
      waveCount: waveCount,
      waveStartWeek: waveStart,
      waveEndWeek: waveEnd,
    );
  }

  /// Selects the anchor slot for D-05's wave label: the first
  /// `SlotRole.main` slot encountered walking [daysInOrder] in order and,
  /// within each day, [allSlots] sorted by `orderIndex` ascending. Day order
  /// is the primary sort key; `orderIndex` only breaks ties within a day.
  ///
  /// Returns `null` when no slot in [allSlots] has `role == SlotRole.main.id`.
  static ProgramExerciseSlotData? selectAnchorSlot({
    required List<ProgramDayData> daysInOrder,
    required List<ProgramExerciseSlotData> allSlots,
  }) {
    for (final day in daysInOrder) {
      final label = day.slotLabel?.isNotEmpty == true
          ? day.slotLabel!
          : day.name;
      final matches = allSlots.where((s) => s.daySlotLabel == label).toList()
        ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
      for (final slot in matches) {
        if (slot.role == SlotRole.main.id) return slot;
      }
    }
    return null;
  }
}
