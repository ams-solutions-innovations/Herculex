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

/// A read still unanswered after this is given up on and tried again on a
/// later sync: two weeks of heart rate comes back in seconds (heuristic).
const _nightVitalsReadTimeout = Duration(seconds: 30);

/// The furthest a [DateTime] reaches either side of 1970, in milliseconds.
const _latestEpochMs = 8640000000000000;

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

/// [fresh], with every signal it has no readings of taken from [stored]:
/// Health Connect answers a failed read with no readings rather than an
/// error, and that must not wipe a signal read before.
NightBiometrics _withStoredSignals(
  NightBiometrics fresh,
  NightBiometrics? stored,
) {
  if (stored == null) return fresh;
  final hr = fresh.hrSamples == 0 ? stored : fresh;
  final hrv = fresh.hrvSamples == 0 ? stored : fresh;
  final resp = fresh.respSamples == 0 ? stored : fresh;
  final spo2 = fresh.spo2Samples == 0 ? stored : fresh;
  final temp = fresh.tempSamples == 0 ? stored : fresh;
  return NightBiometrics(
    dateIso: fresh.dateIso,
    source: hr.source,
    sleepingHrBpm: hr.sleepingHrBpm,
    lowestHrBpm: hr.lowestHrBpm,
    hrSamples: hr.hrSamples,
    hrvSource: hrv.hrvSource,
    hrvMs: hrv.hrvMs,
    hrvMethod: hrv.hrvMethod,
    hrvSamples: hrv.hrvSamples,
    respSource: resp.respSource,
    respRateRpm: resp.respRateRpm,
    respSamples: resp.respSamples,
    spo2Source: spo2.spo2Source,
    spo2Pct: spo2.spo2Pct,
    spo2MinPct: spo2.spo2MinPct,
    spo2Low90Count: spo2.spo2Low90Count,
    spo2Samples: spo2.spo2Samples,
    tempSource: temp.tempSource,
    tempC: temp.tempC,
    tempKind: temp.tempKind,
    tempSamples: temp.tempSamples,
  );
}

/// A stored bedtime or wake time, or null when the value cannot be one.
DateTime? _storedTime(double? ms) =>
    ms == null || !ms.isFinite || ms.abs() > _latestEpochMs
    ? null
    : DateTime.fromMillisecondsSinceEpoch(ms.round());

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
  /// Completes when the vitals read [runDailySync] started behind it is done.
  Future<void> get nightVitalsCatchUp => _nightVitalsCatchUp ?? Future.value();

  /// Asks to read the overnight vitals: read only, and only the types this
  /// phone records, so one it lacks cannot sink the request. It is a yes
  /// only if a vital besides heart rate is granted, where the OS says; a yes
  /// is remembered, since HealthKit never says. A yes makes the 120-night
  /// read due again, for types granted since, then asks Health Connect for
  /// data older than 30 days.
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
    if (already != true) {
      try {
        final answered = await _health.requestAuthorization(
          types,
          permissions: permissions,
        );
        if (!answered) return false;
      } catch (error) {
        debugPrint('Night vitals request failed: $error');
        return false;
      }
    }
    // Health Connect answers yes when any type is granted, heart rate
    // included, which the health sync already has.
    if (!(await _vitalsGrantedByOs(types) ?? true)) return false;
    await _nightVitalsGrants.remember(true);
    await _marks.restartNightVitalsBackfill();
    await _requestVitalsHistory();
    return true;
  }

  /// Whether the overnight vitals may be read: what the OS says
  /// ([_vitalsGrantedByOs]) or, where it will not say, the remembered grant.
  Future<bool> hasNightVitalsAccess() async {
    await _health.configure();
    return await _vitalsGrantedByOs(await _nightVitalTypesHere()) ??
        _nightVitalsGrants.granted;
  }

  /// The OS's answer for the vitals besides heart rate (which the health
  /// sync reads anyway): true when any is granted, false when it says no to
  /// all, null when it will not say (HealthKit, for reads). Asked type by
  /// type, so a type the user left off cannot turn a yes into a no.
  Future<bool?> _vitalsGrantedByOs(List<HealthDataType> types) async {
    var undetermined = false;
    for (final type in types) {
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
    return undetermined ? null : false;
  }

  /// Asks Health Connect, once per vitals grant, to read past the 30 days
  /// before the first grant (ruling D20). A no, or a Health Connect without
  /// the permission, only shortens the back-fill.
  Future<void> _requestVitalsHistory() async {
    if (_health case final HealthHistoryAccess health) {
      try {
        if (!await health.isHistoryAvailable()) return;
        if (await health.isHistoryAuthorized()) return;
        await health.requestHistoryAuthorization();
      } catch (error) {
        debugPrint('Health history request failed: $error');
      }
    }
  }

  /// Reads the vitals of the stored nights of the last [nights] days and
  /// returns how many nights it wrote. A night needs a bedtime and a wake
  /// time and must not be hand-entered; one with no readings is not written.
  /// A night read [_nightVitalsSettledAfter] after waking is done, unless it
  /// is one of the last [_nightVitalsRecentNights]. A signal with no
  /// readings this time keeps what is stored for it.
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

    var incomplete = false;
    final results = <NightBiometrics>[];
    for (final read in _vitalsReads(due)) {
      final vitals = await _readVitals(types, read.from, read.to);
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

    final written = await _db.transaction(() async {
      final stored = {
        for (final n in await store.nightsSince(fromIso)) n.dateIso: n,
      };
      var written = 0;
      for (final night in results) {
        if (night.isEmpty) continue;
        await store.save(
          _withStoredSignals(night, stored[night.dateIso]),
          readAt: now,
        );
        written++;
      }
      return written;
    });
    return (written: written, incomplete: incomplete, fromIso: fromIso);
  }

  /// The daily sync's last step: the last [_nightVitalsRecentNights] nights,
  /// waited for. Anything longer ([_catchUpNightVitals]) runs behind the
  /// sync, one at a time. Nothing here can fail the day's read.
  Future<void> _syncNightVitals() async {
    try {
      if (!await hasNightVitalsAccess()) return;
      final daily = await _importNightVitals(
        nights: _nightVitalsRecentNights,
        rereadSettled: false,
      );
      final rereadFrom = _marks.nightVitalsRereadFrom;
      final failingTooLong =
          _marks.nightVitalsFailedPasses >= nightVitalsMaxFailedPasses;
      if (daily.incomplete && !failingTooLong) {
        await _marks.setNightVitalsRereadFrom(
          rereadFrom != null && rereadFrom.compareTo(daily.fromIso) < 0
              ? rereadFrom
              : daily.fromIso,
        );
      } else if (!daily.incomplete &&
          rereadFrom == null &&
          _marks.nightVitalsBackfilled) {
        // A clean read with nothing waiting: whatever failed has passed.
        await _marks.setNightVitalsFailedPasses(0);
      }
      if (!_marks.nightVitalsBackfilled ||
          _marks.nightVitalsRereadFrom != null) {
        _nightVitalsCatchUp ??= _catchUpNightVitals().whenComplete(
          () => _nightVitalsCatchUp = null,
        );
      }
    } catch (error) {
      // Errors too: a corrupt mark or stored time, a closed database.
      debugPrint('Night vitals import failed: $error');
    }
  }

  /// The [_nightVitalsBackfillNights]-night back-fill, or a re-read of the
  /// nights a failed read left short, settled nights included. The back-fill
  /// waits for the sleep history: until it is in (a fresh install, a wipe)
  /// most nights have no bedtime to read around. A pass whose read failed
  /// runs again on the next sync, until one gets through or
  /// [nightVitalsMaxFailedPasses] in a row have failed.
  Future<void> _catchUpNightVitals() async {
    try {
      await pastSleepImport;
      final backfill = !_marks.nightVitalsBackfilled;
      if (backfill && !_marks.sleepHistoryImported) return;
      final rereadFrom = _marks.nightVitalsRereadFrom;
      if (!backfill && rereadFrom == null) return;
      final pass = await _importNightVitals(
        nights: backfill
            ? _nightVitalsBackfillNights
            : _nightsSince(rereadFrom),
        rereadSettled: true,
      );

      final failedPasses = pass.incomplete
          ? (_marks.nightVitalsFailedPasses + 1).clamp(
              0,
              nightVitalsMaxFailedPasses,
            )
          : 0;
      await _marks.setNightVitalsFailedPasses(failedPasses);
      if (pass.incomplete && failedPasses < nightVitalsMaxFailedPasses) return;
      // Read through, or failing for too long to wait for. A mark a sync
      // left while this ran stays for the next one.
      if (_marks.nightVitalsRereadFrom == rereadFrom) {
        await _marks.setNightVitalsRereadFrom(null);
      }
      if (backfill) await _marks.markNightVitalsBackfilled();
    } catch (error) {
      debugPrint('Night vitals catch-up failed: $error');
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
      final bedtime = _storedTime(night[SleepKinds.bedtime]);
      final wakeTime = _storedTime(night[SleepKinds.wakeTime]);
      if (bedtime == null || wakeTime == null || _isHandEntered(night)) {
        continue;
      }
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
  /// [transient] when a read failed in a way that may pass when asked again
  /// (not a missing or ungranted type).
  Future<({List<BiometricSample> samples, bool transient})> _readVitals(
    List<HealthDataType> types,
    DateTime from,
    DateTime to,
  ) async {
    final samples = <BiometricSample>{};
    var transient = false;
    for (final type in types) {
      final kind = _vitalKinds[type];
      if (kind == null) continue;
      try {
        final points = await _health
            .getHealthDataFromTypes(types: [type], startTime: from, endTime: to)
            .timeout(_nightVitalsReadTimeout);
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
        // Not on this phone, not granted, timed out, or the store failed.
        debugPrint('Night vitals read of ${type.name} failed: $error');
        transient = transient || !_isLastingReadError(error);
      }
    }
    return (samples: samples.toList(), transient: transient);
  }
}
