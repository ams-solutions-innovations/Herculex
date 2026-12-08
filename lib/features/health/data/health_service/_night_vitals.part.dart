part of '../health_service.dart';

/// The overnight vitals read on [platform]. Apple Health keeps HRV as SDNN
/// and a wrist temperature, Health Connect RMSSD and a skin temperature.
/// Other platforms have no health store.
List<HealthDataType> nightVitalTypes(TargetPlatform platform) =>
    switch (platform) {
      TargetPlatform.iOS => const [
        HealthDataType.HEART_RATE,
        HealthDataType.HEART_RATE_VARIABILITY_SDNN,
        HealthDataType.RESPIRATORY_RATE,
        HealthDataType.BLOOD_OXYGEN,
        HealthDataType.SLEEP_WRIST_TEMPERATURE,
      ],
      TargetPlatform.android => const [
        HealthDataType.HEART_RATE,
        HealthDataType.HEART_RATE_VARIABILITY_RMSSD,
        HealthDataType.RESPIRATORY_RATE,
        HealthDataType.BLOOD_OXYGEN,
        HealthDataType.SKIN_TEMPERATURE,
      ],
      _ => const [],
    };

const _vitalKinds = {
  HealthDataType.HEART_RATE: BiometricKind.heartRate,
  HealthDataType.HEART_RATE_VARIABILITY_SDNN: BiometricKind.hrvSdnn,
  HealthDataType.HEART_RATE_VARIABILITY_RMSSD: BiometricKind.hrvRmssd,
  HealthDataType.RESPIRATORY_RATE: BiometricKind.respiratoryRate,
  HealthDataType.BLOOD_OXYGEN: BiometricKind.bloodOxygen,
  HealthDataType.SLEEP_WRIST_TEMPERATURE: BiometricKind.wristTemperature,
  HealthDataType.SKIN_TEMPERATURE: BiometricKind.skinTemperature,
};

/// Read once when access is first given: the spec's pattern window (§4,
/// "last 120 nights").
const _nightVitalsBackfillNights = 120;

/// One read spans at most this many days of every-few-minutes heart rate
/// (heuristic).
const _nightVitalsChunkDays = 14;

/// Reads reach this far either side of a night: wider than the 30 minutes
/// [nightBiometricsFrom] counts, so nothing it would use is missed.
const _nightVitalsReadMargin = Duration(hours: 1);

/// A night read this long after waking has had time to arrive from the watch
/// or ring, and is not read again (heuristic).
const _nightVitalsSettledAfter = Duration(hours: 6);

/// The last nights, read again on every sync whatever their state, for
/// devices that sync days late (heuristic).
const _nightVitalsRecentNights = 3;

/// Syncs in a row with a failed vitals read before they stop being read
/// again: past a few, the failure is not a passing one (heuristic).
const nightVitalsMaxFailedPasses = 5;

typedef _VitalsNight = ({String dateIso, DateTime bedtime, DateTime wakeTime});

typedef _VitalsRead = ({DateTime from, DateTime to, List<_VitalsNight> nights});

/// A reading's number. Health Connect gives skin temperature as a change from
/// the device's baseline, plus the baseline when it knows it.
double? _vitalValue(HealthValue value) => switch (value) {
  NumericHealthValue(:final numericValue) => numericValue.toDouble(),
  SkinTemperatureHealthValue(:final temperature, :final temperatureDelta) =>
    temperature ?? temperatureDelta,
  _ => null,
};

/// Phrases of a read error that asking again will not fix: the type is not
/// on this phone (the plugin's "Not available", iOS's "Invalid dataTypeKey"),
/// Health Connect is not installed, or the read is not granted.
const _lastingReadErrors = [
  'not available',
  'invalid',
  'not installed',
  'permission',
  'denied',
  'authoriz',
];

bool _isLastingReadError(Object error) {
  final message = error.toString().toLowerCase();
  return _lastingReadErrors.any(message.contains);
}

/// How many readings of [kind] the stored [night] was built from.
int _samplesOf(NightBiometrics night, BiometricKind kind) => switch (kind) {
  BiometricKind.heartRate => night.hrSamples,
  BiometricKind.hrvSdnn || BiometricKind.hrvRmssd => night.hrvSamples,
  BiometricKind.respiratoryRate => night.respSamples,
  BiometricKind.bloodOxygen => night.spo2Samples,
  BiometricKind.wristTemperature ||
  BiometricKind.skinTemperature => night.tempSamples,
};

/// Reads of at most [_nightVitalsChunkDays] days, each around whole nights,
/// so no night is split between two reads. [nights] are in bedtime order.
List<_VitalsRead> _vitalsReads(List<_VitalsNight> nights) {
  final reads = <_VitalsRead>[];
  for (final night in nights) {
    final from = night.bedtime.subtract(_nightVitalsReadMargin);
    final to = night.wakeTime.add(_nightVitalsReadMargin);
    final last = reads.lastOrNull;
    if (last != null && !to.isAfter(last.from.addDays(_nightVitalsChunkDays))) {
      reads.last = (
        from: last.from,
        to: to.isAfter(last.to) ? to : last.to,
        nights: [...last.nights, night],
      );
    } else {
      reads.add((from: from, to: to, nights: [night]));
    }
  }
  return reads;
}

/// Overnight heart rate, HRV, breathing rate, blood oxygen and temperature,
/// with their own permission set. The sync's set ([HealthService._syncTypes])
/// stays as it is: Health Connect answers "not granted" to a set with a type
/// someone who connected earlier never saw.
extension HealthNightVitals on HealthService {
  /// Asks to read the overnight vitals: read only, and only the types this
  /// phone records, so one it lacks cannot sink the request. A yes is
  /// remembered, since HealthKit never confirms one.
  Future<bool> requestNightVitalsAccess() async {
    await _health.configure();
    final types = await _nightVitalTypesHere();
    if (types.isEmpty) return false;
    final permissions = [for (final _ in types) HealthDataAccess.READ];
    bool? already;
    try {
      // Asking again for what is granted can block (plugin docs).
      already = await _health.hasPermissions(types, permissions: permissions);
    } catch (_) {
      // Undetermined: ask.
    }
    var granted = already ?? false;
    if (!granted) {
      try {
        granted = await _health.requestAuthorization(
          types,
          permissions: permissions,
        );
      } catch (error) {
        debugPrint('Night vitals request failed: $error');
        return false;
      }
    }
    if (granted) await _nightVitalsGrants.remember(true);
    return granted;
  }

  /// Whether the overnight vitals may be read. A definite answer from the OS
  /// wins: yes when any vital besides heart rate (which the health sync reads
  /// anyway) is granted, no when none is. HealthKit answers null for reads,
  /// so there the remembered grant decides. Asked type by type, so a type
  /// this phone lacks, or the user left off, cannot turn a yes into a no.
  Future<bool> hasNightVitalsAccess() async {
    await _health.configure();
    var undetermined = false;
    for (final type in await _nightVitalTypesHere()) {
      if (type == HealthDataType.HEART_RATE) continue;
      try {
        final answer = await _health.hasPermissions(
          [type],
          permissions: const [HealthDataAccess.READ],
        );
        if (answer == true) return true;
        if (answer == null) undetermined = true;
      } catch (_) {
        undetermined = true;
      }
    }
    return undetermined && _nightVitalsGrants.granted;
  }

  /// Reads the vitals of the stored nights of the last [nights] days and
  /// returns how many nights it wrote. A night needs a bedtime and a wake
  /// time and must not be hand-entered; one with no readings is not written.
  /// A night read [_nightVitalsSettledAfter] after waking is done, unless it
  /// is one of the last [_nightVitalsRecentNights]. When a type cannot be
  /// read, a stored night that has readings of it is left as it is.
  Future<int> importNightVitals({int nights = 3}) async =>
      (await _importNightVitals(nights: nights, rereadSettled: false)).written;

  /// [importNightVitals], also reading settled nights when [rereadSettled].
  /// [incomplete] when a type that should have been readable failed: the
  /// nights of this pass may lack a signal and need reading again.
  Future<({int written, bool incomplete, String fromIso})> _importNightVitals({
    required int nights,
    required bool rereadSettled,
  }) async {
    final now = _clock.now();
    final fromIso = _formatDateIso(now.dateOnly.addDays(1 - nights));
    final store = NightBiometricsStore(_db);
    final due = await _nightsDueForVitals(
      store,
      now.dateOnly,
      fromIso,
      rereadSettled: rereadSettled,
    );
    if (due.isEmpty) return (written: 0, incomplete: false, fromIso: fromIso);
    await _health.configure();
    final types = await _nightVitalTypesHere();

    final failed = <BiometricKind>{};
    var incomplete = false;
    final results = <NightBiometrics>[];
    for (final read in _vitalsReads(due)) {
      final vitals = await _readVitals(types, read.from, read.to);
      failed.addAll(vitals.failed);
      incomplete = incomplete || vitals.transient;
      for (final night in read.nights) {
        results.add(
          nightBiometricsFrom(
            dateIso: night.dateIso,
            bedtime: night.bedtime,
            wakeTime: night.wakeTime,
            samples: vitals.samples,
          ),
        );
      }
    }

    final earliestIso = due
        .map((n) => n.dateIso)
        .reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
    final stored = failed.isEmpty
        ? const <String, NightBiometrics>{}
        : {
            for (final n in await store.watchSince(earliestIso).first)
              n.dateIso: n,
          };
    final written = await _db.transaction(() async {
      var written = 0;
      for (final night in results) {
        if (night.isEmpty) continue;
        final before = stored[night.dateIso];
        if (before != null && failed.any((k) => _samplesOf(before, k) > 0)) {
          continue;
        }
        await store.save(night, readAt: now);
        written++;
      }
      return written;
    });
    return (written: written, incomplete: incomplete, fromIso: fromIso);
  }

  /// The daily sync's last step: the last few nights or, the first time
  /// after access is given, the last [_nightVitalsBackfillNights]. A pass
  /// whose read failed is read again on the next sync, settled nights
  /// included, until one succeeds or [nightVitalsMaxFailedPasses] in a row
  /// have failed. A failure here never touches the day's read.
  Future<void> _syncNightVitals() async {
    try {
      if (!await hasNightVitalsAccess()) return;
      final backfill = !_marks.nightVitalsBackfilled;
      // Only nights with a bedtime get vitals. Until the sleep history is in
      // (a fresh install, a wipe) most have none, so the back-fill counts as
      // done only if the history was in before it began.
      final historyIn = _marks.sleepHistoryImported;
      final rereadFrom = _marks.nightVitalsRereadFrom;
      final pass = await _importNightVitals(
        nights: backfill
            ? _nightVitalsBackfillNights
            : _nightsSince(rereadFrom),
        rereadSettled: backfill || rereadFrom != null,
      );

      final failedPasses = pass.incomplete
          ? (_marks.nightVitalsFailedPasses + 1).clamp(
              0,
              nightVitalsMaxFailedPasses,
            )
          : 0;
      await _marks.setNightVitalsFailedPasses(failedPasses);
      if (pass.incomplete && failedPasses < nightVitalsMaxFailedPasses) {
        // An unfinished back-fill runs again whole; a daily pass leaves
        // where to read again from.
        if (!backfill) {
          await _marks.setNightVitalsRereadFrom(
            rereadFrom != null && rereadFrom.compareTo(pass.fromIso) < 0
                ? rereadFrom
                : pass.fromIso,
          );
        }
        return;
      }
      // Read through, or failing for too long to wait for.
      await _marks.setNightVitalsRereadFrom(null);
      if (backfill && historyIn) await _marks.markNightVitalsBackfilled();
    } on Exception catch (error) {
      debugPrint('Night vitals import failed: $error');
    }
  }

  /// The nights from [fromIso] to today, at least the usual daily few and at
  /// most a back-fill's worth.
  int _nightsSince(String? fromIso) {
    final from = fromIso == null ? null : DateTime.tryParse(fromIso);
    if (from == null) return _nightVitalsRecentNights;
    final days = from.calendarDaysUntil(_clock.now().dateOnly) + 1;
    return days.clamp(_nightVitalsRecentNights, _nightVitalsBackfillNights);
  }

  /// [nightVitalTypes] for this phone, less any type it cannot record.
  Future<List<HealthDataType>> _nightVitalTypesHere() async {
    if (kIsWeb) return const [];
    final types = nightVitalTypes(defaultTargetPlatform);
    if (_health case final HealthTypeAvailability health) {
      return [
        for (final type in types)
          if (await _availableHere(health, type)) type,
      ];
    }
    return types;
  }

  Future<bool> _availableHere(
    HealthTypeAvailability health,
    HealthDataType type,
  ) async {
    try {
      return await health.isAvailableOnDevice(type);
    } catch (_) {
      return false;
    }
  }

  /// The stored nights from [fromIso] on that need their vitals read, in
  /// bedtime order. With [rereadSettled], settled nights are read too.
  Future<List<_VitalsNight>> _nightsDueForVitals(
    NightBiometricsStore store,
    DateTime today,
    String fromIso, {
    required bool rereadSettled,
  }) async {
    final recentIso = _formatDateIso(
      today.addDays(1 - _nightVitalsRecentNights),
    );
    final query = _db.select(_db.healthSamples)
      ..where(
        (t) =>
            t.kind.isIn(SleepKinds.all) &
            t.dateIso.isBiggerOrEqualValue(fromIso),
      );
    final byDay = <String, Map<String, double>>{};
    for (final s in await query.get()) {
      (byDay[s.dateIso] ??= {})[s.kind] = s.value;
    }

    final due = <_VitalsNight>[];
    for (final MapEntry(key: dateIso, value: night) in byDay.entries) {
      final bed = night[SleepKinds.bedtime];
      final wake = night[SleepKinds.wakeTime];
      if (bed == null || wake == null || _isHandEntered(night)) continue;
      final bedtime = DateTime.fromMillisecondsSinceEpoch(bed.round());
      final wakeTime = DateTime.fromMillisecondsSinceEpoch(wake.round());
      if (!wakeTime.isAfter(bedtime)) continue;
      if (!rereadSettled && dateIso.compareTo(recentIso) < 0) {
        final readAt = await store.readAtFor(dateIso);
        if (readAt != null &&
            readAt.isAfter(wakeTime.add(_nightVitalsSettledAfter))) {
          continue;
        }
      }
      due.add((dateIso: dateIso, bedtime: bedtime, wakeTime: wakeTime));
    }
    return due..sort((a, b) => a.bedtime.compareTo(b.bedtime));
  }

  /// One read per type: the plugin fails a whole read over one type, and a
  /// type that fails here costs only its own readings. A reading the store
  /// returns twice (same type, source, times and value) counts once.
  /// [failed] holds every kind whose read threw; [transient] says one of
  /// them may work when asked again (not a missing or ungranted type).
  Future<
    ({List<BiometricSample> samples, Set<BiometricKind> failed, bool transient})
  >
  _readVitals(List<HealthDataType> types, DateTime from, DateTime to) async {
    final samples = <BiometricSample>{};
    final failed = <BiometricKind>{};
    var transient = false;
    for (final type in types) {
      final kind = _vitalKinds[type];
      if (kind == null) continue;
      try {
        final points = await _health.getHealthDataFromTypes(
          types: [type],
          startTime: from,
          endTime: to,
        );
        for (final p in points) {
          final value = _vitalValue(p.value);
          if (p.type != type || value == null) continue;
          samples.add((
            from: p.dateFrom,
            to: p.dateTo,
            kind: kind,
            value: value,
            // iOS tells devices apart by id, Health Connect apps by name.
            source: '${p.sourceId}|${p.sourceName}',
          ));
        }
      } catch (error) {
        // Not on this phone, not granted, or the store failed.
        debugPrint('Night vitals read of ${type.name} failed: $error');
        failed.add(kind);
        transient = transient || !_isLastingReadError(error);
      }
    }
    return (samples: samples.toList(), failed: failed, transient: transient);
  }
}
