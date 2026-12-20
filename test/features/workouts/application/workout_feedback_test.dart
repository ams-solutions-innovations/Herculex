// ignore: depend_on_referenced_packages (ships with flutter_test)
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workouts/application/rest_timer_controller.dart';
import 'package:herculex/features/workouts/application/workout_feedback.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';
import 'package:herculex/features/workouts/domain/workout_sound.dart';
import 'package:herculex/services/platform/workout_sound_player.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/fake_clock.dart';

class _RecordingPlayer implements WorkoutSoundPlayer {
  final played = <({WorkoutSound sound, double volume})>[];

  @override
  Future<void> play(WorkoutSound sound, {required double volume}) async {
    played.add((sound: sound, volume: volume));
  }
}

void main() {
  late _RecordingPlayer player;
  late FakeClock clock;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    player = _RecordingPlayer();
    clock = FakeClock(DateTime(2026, 12, 20, 18));
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        workoutSoundPlayerProvider.overrideWithValue(player),
        clockProvider.overrideWithValue(clock),
      ],
    );
    addTearDown(container.dispose);
  });

  group('rest timer sound', () {
    test('is off by default: a finished rest makes no sound', () async {
      await container.read(workoutFeedbackProvider).onRestFinished();

      expect(player.played, isEmpty);
    });

    test('plays the chosen sound at the chosen volume', () async {
      await container
          .read(restTimerSoundProvider.notifier)
          .set(RestTimerSound.chime);
      await container.read(workoutSoundVolumeProvider.notifier).set(0.4);

      await container.read(workoutFeedbackProvider).onRestFinished();

      expect(player.played, [(sound: WorkoutSound.timerChime, volume: 0.4)]);
    });

    test('the beeps option plays the beeps file', () async {
      await container
          .read(restTimerSoundProvider.notifier)
          .set(RestTimerSound.beep);

      await container.read(workoutFeedbackProvider).onRestFinished();

      expect(player.played.single.sound, WorkoutSound.timerBeep);
    });

    test('the rest timer itself plays it when the countdown runs out', () {
      fakeAsync((async) {
        container.read(restTimerSoundProvider.notifier).set(RestTimerSound.beep);
        async.flushMicrotasks();

        container.read(restTimerProvider.notifier).start(seconds: 0);
        async.elapse(const Duration(seconds: 2));

        expect(player.played.map((p) => p.sound), [WorkoutSound.timerBeep]);
        expect(container.read(restTimerProvider).isRunning, isFalse);
      });
    });

    test('skipping the rest does not play it', () {
      fakeAsync((async) {
        container.read(restTimerSoundProvider.notifier).set(RestTimerSound.beep);
        async.flushMicrotasks();

        final timer = container.read(restTimerProvider.notifier)
          ..start(seconds: 0);
        timer.cancel();
        async.elapse(const Duration(seconds: 2));

        expect(player.played, isEmpty);
      });
    });
  });

  group('check-set sound', () {
    test('is off by default', () async {
      await container.read(workoutFeedbackProvider).onSetChecked();

      expect(player.played, isEmpty);
    });

    test('plays a tick at the chosen volume when switched on', () async {
      await container.read(checkSetSoundProvider.notifier).set(true);
      await container.read(workoutSoundVolumeProvider.notifier).set(0.25);

      await container.read(workoutFeedbackProvider).onSetChecked();

      expect(player.played, [(sound: WorkoutSound.setCheck, volume: 0.25)]);
    });
  });

  group('volume', () {
    test('is kept between 0 and 1', () async {
      final notifier = container.read(workoutSoundVolumeProvider.notifier);

      await notifier.set(3);
      expect(container.read(workoutSoundVolumeProvider), 1.0);

      await notifier.set(-1);
      expect(container.read(workoutSoundVolumeProvider), 0.0);
    });

    test('is remembered', () async {
      await container.read(workoutSoundVolumeProvider.notifier).set(0.3);
      final prefs = container.read(sharedPreferencesProvider);

      expect(prefs.getDouble(WorkoutSoundVolumeNotifier.prefsKey), 0.3);
    });
  });
}
