part of '../health_service.dart';

/// What the vitals import does behind the daily sync: the last nights' pass
/// (which [HealthNightVitals._syncNightVitals] waits for, within a deadline),
/// the back-fill and re-reads that follow it, and the once-a-day sweep.
extension HealthNightVitalsCatchUp on HealthService {
  Future<void> _dailyNightVitals() async {
    final generation = LocalWipeGeneration.current;
    try {
      final daily = await _importNightVitals(
        nights: _nightVitalsRecentNights,
        rereadSettled: false,
        wipeGeneration: generation,
      );
      LocalWipeGeneration.ensureUnchangedSince(generation);
      final failingTooLong =
          _marks.nightVitalsFailedPasses >= nightVitalsMaxFailedPasses;
      if (daily.interrupted || (daily.failed && !failingTooLong)) {
        await _askRereadFrom(daily.fromIso);
      } else if (!daily.failed &&
          _marks.nightVitalsRereadFrom == null &&
          _marks.nightVitalsBackfilled) {
        // A clean read with nothing waiting: whatever failed has passed.
        await _marks.setNightVitalsFailedPasses(0);
      }
      if (_catchUpDue()) {
        _nightVitalsCatchUp ??= _catchUpNightVitals().whenComplete(
          () => _nightVitalsCatchUp = null,
        );
      }
    } on LocalDataWipedException {
      // The next account starts over.
    } catch (error) {
      debugPrint('Night vitals import failed: $error');
    }
  }

  /// Whether there is anything for [_catchUpNightVitals] to do today.
  bool _catchUpDue() =>
      !_marks.nightVitalsBackfilled ||
      _marks.nightVitalsRereadFrom != null ||
      _nightVitalsSweptOn != _formatDateIso(_clock.now());

  /// Has the nights from [fromIso] read again, with those already waiting.
  Future<void> _askRereadFrom(String fromIso) {
    final waiting = _marks.nightVitalsRereadFrom;
    return _marks.setNightVitalsRereadFrom(
      waiting != null && waiting.compareTo(fromIso) < 0 ? waiting : fromIso,
    );
  }

  /// The [_nightVitalsBackfillNights]-night back-fill, or a re-read of the
  /// nights a failed read left short, settled nights included; then, once a
  /// day, the last [_nightVitalsSweepNights] nights (those the sleep back-fill
  /// brought in days late). The back-fill waits for the sleep history: until
  /// it is in (a fresh install, a wipe) most nights have no bedtime to read
  /// around. A pass whose read failed runs again on the next sync, until one
  /// gets through or [nightVitalsMaxFailedPasses] in a row have failed. A pass
  /// the app left the screen during is no failure and runs again too.
  Future<void> _catchUpNightVitals() async {
    final generation = LocalWipeGeneration.current;
    try {
      await pastSleepImport;
      final backfill = !_marks.nightVitalsBackfilled;
      if (backfill && !_marks.sleepHistoryImported) return;
      final rereadFrom = _marks.nightVitalsRereadFrom;
      if (backfill || rereadFrom != null) {
        final pass = await _importNightVitals(
          nights: backfill
              ? _nightVitalsBackfillNights
              : _nightsSince(rereadFrom),
          rereadSettled: true,
          wipeGeneration: generation,
        );
        LocalWipeGeneration.ensureUnchangedSince(generation);
        if (pass.interrupted) return;
        final failedPasses = pass.failed
            ? (_marks.nightVitalsFailedPasses + 1).clamp(
                0,
                nightVitalsMaxFailedPasses,
              )
            : 0;
        await _marks.setNightVitalsFailedPasses(failedPasses);
        if (pass.failed && failedPasses < nightVitalsMaxFailedPasses) return;
        // Read through, or failing for too long to wait for. A mark a sync
        // left while this ran stays for the next one.
        if (_marks.nightVitalsRereadFrom == rereadFrom) {
          await _marks.setNightVitalsRereadFrom(null);
        }
        if (backfill) {
          await _marks.markNightVitalsBackfilled();
          _nightVitalsSweptOn = _formatDateIso(_clock.now());
          return;
        }
      }
      await _sweepRecentNightVitals(generation);
    } on LocalDataWipedException {
      // The next account starts over.
    } catch (error) {
      debugPrint('Night vitals catch-up failed: $error');
    }
  }

  /// The once-a-day look at the last [_nightVitalsSweepNights] nights, for
  /// those with no vitals yet: settled nights are left alone. A night this
  /// read short is handed to the re-read ([_askRereadFrom]).
  Future<void> _sweepRecentNightVitals(int generation) async {
    final todayIso = _formatDateIso(_clock.now());
    if (_nightVitalsSweptOn == todayIso) return;
    final sweep = await _importNightVitals(
      nights: _nightVitalsSweepNights,
      rereadSettled: false,
      wipeGeneration: generation,
    );
    LocalWipeGeneration.ensureUnchangedSince(generation);
    final failingTooLong =
        _marks.nightVitalsFailedPasses >= nightVitalsMaxFailedPasses;
    if (sweep.interrupted || (sweep.failed && !failingTooLong)) {
      await _askRereadFrom(sweep.fromIso);
    }
    _nightVitalsSweptOn = todayIso;
  }

  /// The nights from [fromIso] to today, at least the usual daily few and at
  /// most a back-fill's worth.
  int _nightsSince(String? fromIso) {
    final from = fromIso == null ? null : DateTime.tryParse(fromIso);
    if (from == null) return _nightVitalsRecentNights;
    final days = from.calendarDaysUntil(_clock.now().dateOnly) + 1;
    return days.clamp(_nightVitalsRecentNights, _nightVitalsBackfillNights);
  }
}
