import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/features/sleep/data/sleep_trial_repository.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_trial.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _trial = SleepTrial(
  id: 't1',
  avoid: DayExposure.lateCaffeine,
  outcome: PatternOutcome.sleepingHr,
  startIso: '2026-12-10',
);

Future<SleepTrialRepository> _repo([
  Map<String, Object> values = const {},
]) async {
  SharedPreferences.setMockInitialValues(values);
  return SleepTrialRepository(await SharedPreferences.getInstance());
}

void main() {
  test('nothing is stored at first', () async {
    expect((await _repo()).current(), isNull);
  });

  test('a saved trial comes back', () async {
    final repo = await _repo();
    await repo.save(_trial);

    final back = repo.current();
    expect(back?.id, 't1');
    expect(back?.avoid, DayExposure.lateCaffeine);
    expect(back?.outcome, PatternOutcome.sleepingHr);
    expect(back?.startIso, '2026-12-10');
  });

  test('saving again replaces it', () async {
    final repo = await _repo();
    await repo.save(_trial);
    await repo.save(
      const SleepTrial(
        id: 't2',
        avoid: DayExposure.alcohol,
        outcome: PatternOutcome.hrv,
        startIso: '2026-12-20',
      ),
    );

    expect(repo.current()?.id, 't2');
  });

  test('clearing removes it', () async {
    final repo = await _repo();
    await repo.save(_trial);
    await repo.clear();

    expect(repo.current(), isNull);
  });

  test('a damaged value is no trial, not a crash', () async {
    for (final raw in <Object>['{not json', '[]', '"x"', '{"id": 3}', 7]) {
      final repo = await _repo({SleepTrialRepository.prefsKey: raw});
      expect(repo.current(), isNull, reason: '$raw');
    }
  });

  test('trial key never syncs', () {
    expect(
      SyncedPreferenceKeys.isSynced(SleepTrialRepository.prefsKey),
      isFalse,
    );
  });
}
