import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workout_scan/application/workout_scan_controller.dart';
import 'package:herculex/features/workout_scan/domain/scan_match.dart';
import 'package:herculex/features/workout_scan/domain/scanned_workout.dart';
import 'package:herculex/features/workout_scan/presentation/workout_scan_view.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';

const _draft = ScannedWorkout(
  title: 'Pull day',
  photosAnalyzed: 2,
  exercises: [
    ScannedExercise(
      name: 'Lat Pulldown',
      notes: 'slow negatives',
      sets: [
        ScannedSet(reps: 10, weightKg: 50),
        ScannedSet(reps: 8, weightKg: 55),
      ],
    ),
    ScannedExercise(name: 'Odd Machine Row', sets: [ScannedSet(reps: 12)]),
  ],
);

XFile _image(int i) =>
    XFile.fromData(Uint8List.fromList([i]), name: 's$i.png', path: 's$i.png');

/// A controller held in a fixed state that records what the screen asks of it.
class _Controller extends WorkoutScanController {
  _Controller(this.initial);

  final WorkoutScanState initial;
  final calls = <String>[];
  ScannedExercise? edited;
  int? editedIndex;

  @override
  WorkoutScanState build() => initial;

  @override
  Future<void> read({String? note}) async => calls.add('read:$note');

  @override
  void removeImage(int index) => calls.add('removeImage:$index');

  @override
  Future<void> removeExercise(int index) async =>
      calls.add('removeExercise:$index');

  @override
  Future<void> editExercise(int index, ScannedExercise exercise) async {
    editedIndex = index;
    edited = exercise;
  }

  @override
  Future<void> saveAsTemplate() async => calls.add('template');

  @override
  Future<void> logAsWorkout({DateTime? endedAt}) async =>
      calls.add('log:${endedAt ?? 'now'}');

  @override
  void reset() => calls.add('reset');

  @override
  void setTitle(String title) => calls.add('title:$title');
}

/// [settle] is false while a progress indicator spins: it never settles.
Future<_Controller> _pump(
  WidgetTester tester,
  WorkoutScanState state, {
  bool settle = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final controller = _Controller(state);
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 20, 18))),
        workoutScanControllerProvider.overrideWith(() => controller),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const WorkoutScanView()),
          ],
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return controller;
}

ScanReview _review({bool busy = false, String? notice, ScannedWorkout? draft}) {
  final d = draft ?? _draft;
  return ScanReview(
    draft: d,
    matches: [
      for (final e in d.exercises)
        e.name == 'Lat Pulldown'
            ? const ScanMatch.existing('Lat Pulldown (Wide Grip)')
            : const ScanMatch.created(),
    ],
    title: 'Pull day',
    busy: busy,
    notice: notice,
  );
}

void main() {
  group('choosing screenshots', () {
    testWidgets('read is off until an image is chosen', (tester) async {
      await _pump(tester, const ScanPicking([]));
      expect(find.text('Choose screenshots'), findsOneWidget);
      final read = tester.widget<FilledButton>(
        find.byKey(const ValueKey('scan-read')),
      );
      expect(read.onPressed, isNull);
    });

    testWidgets('with images it shows them and reads them with the note', (
      tester,
    ) async {
      final c = await _pump(tester, ScanPicking([_image(1), _image(2)]));
      expect(find.byKey(const ValueKey('scan-photo-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('scan-photo-1')), findsOneWidget);
      expect(find.text('Add more (2 of 6)'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'weights in lb');
      await tester.tap(find.byKey(const ValueKey('scan-read')));
      expect(c.calls, ['read:weights in lb']);
    });

    testWidgets('an image can be removed', (tester) async {
      final c = await _pump(tester, ScanPicking([_image(1), _image(2)]));
      await tester.tap(find.byTooltip('Remove image').last);
      expect(c.calls, ['removeImage:1']);
    });

    testWidgets('a failed reading says why and offers another try', (
      tester,
    ) async {
      final c = await _pump(
        tester,
        ScanFailed('No workout found in that image.', [_image(1)]),
      );
      expect(find.text('No workout found in that image.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('scan-read')));
      expect(c.calls, ['read:']);
    });
  });

  testWidgets('reading shows progress and nothing to press', (tester) async {
    await _pump(
      tester,
      ScanReading([_image(1), _image(2), _image(3)]),
      settle: false,
    );
    expect(find.text('Reading your 3 screenshots…'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  group('review', () {
    testWidgets('lists every exercise with its match and its sets', (
      tester,
    ) async {
      await _pump(tester, _review());
      expect(
        find.text('2 exercises · 3 sets', skipOffstage: false),
        findsNothing,
      );
      expect(find.textContaining('2 exercises · 3 sets'), findsOneWidget);
      expect(find.text('Lat Pulldown'), findsOneWidget);
      expect(find.text('Matches Lat Pulldown (Wide Grip)'), findsOneWidget);
      expect(find.text('New exercise: added to your library'), findsOneWidget);
      expect(find.text('10 × 50 kg   ·   8 × 55 kg'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('slow negatives'), findsOneWidget);
    });

    testWidgets('Save as template and Log as workout are the only savers', (
      tester,
    ) async {
      final c = await _pump(tester, _review());
      expect(c.calls, isEmpty);
      await tester.tap(find.byKey(const ValueKey('scan-save-template')));
      await tester.tap(find.byKey(const ValueKey('scan-log')));
      expect(c.calls, ['template', 'log:now']);
    });

    testWidgets('typing a name goes to the controller', (tester) async {
      final c = await _pump(tester, _review());
      await tester.enterText(
        find.byKey(const ValueKey('scan-title')),
        'Back day',
      );
      expect(c.calls, ['title:Back day']);
    });

    testWidgets('a draft with no set to log cannot be logged, only saved', (
      tester,
    ) async {
      await _pump(
        tester,
        _review(
          draft: const ScannedWorkout(
            exercises: [ScannedExercise(name: 'Plank')],
          ),
        ),
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const ValueKey('scan-log')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('scan-save-template')),
            )
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('while saving every button is off', (tester) async {
      await _pump(tester, _review(busy: true), settle: false);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('scan-save-template')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const ValueKey('scan-log')))
            .onPressed,
        isNull,
      );
    });

    testWidgets('a notice from a failed save is shown', (tester) async {
      await _pump(tester, _review(notice: 'Nothing was saved. Try again.'));
      expect(find.text('Nothing was saved. Try again.'), findsOneWidget);
    });

    testWidgets('an exercise can be removed', (tester) async {
      final c = await _pump(tester, _review());
      await tester.tap(find.byTooltip('Remove exercise').last);
      expect(c.calls, ['removeExercise:1']);
    });

    testWidgets('editing an exercise returns the corrected sets', (
      tester,
    ) async {
      final c = await _pump(tester, _review());
      await tester.tap(find.byTooltip('Edit exercise').first);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('scan-edit-name')),
        'Lat Pulldown (Wide Grip)',
      );
      await tester.enterText(
        find.byKey(const ValueKey('scan-edit-reps-0')),
        '12',
      );
      await tester.enterText(
        find.byKey(const ValueKey('scan-edit-weight-1')),
        '57,5',
      );
      await tester.tap(find.byKey(const ValueKey('scan-edit-add-set')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('scan-edit-save')));
      await tester.pumpAndSettle();

      expect(c.editedIndex, 0);
      final edited = c.edited!;
      expect(edited.name, 'Lat Pulldown (Wide Grip)');
      expect(edited.notes, 'slow negatives');
      expect(edited.sets.map((s) => s.reps), [12, 8, null]);
      expect(edited.sets.map((s) => s.weightKg), [50, 57.5, null]);
    });

    testWidgets('closing the editor without Done changes nothing', (
      tester,
    ) async {
      final c = await _pump(tester, _review());
      await tester.tap(find.byTooltip('Edit exercise').first);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(c.edited, isNull);
    });

    testWidgets('start over goes back to choosing', (tester) async {
      final c = await _pump(tester, _review());
      await tester.tap(find.text('Start over'));
      expect(c.calls, ['reset']);
    });
  });

  testWidgets('after saving, the result and a way to scan again', (
    tester,
  ) async {
    final c = await _pump(
      tester,
      const ScanDone('Saved “Pull day” as a template', detail: 'Nice.'),
    );
    expect(find.text('Saved “Pull day” as a template'), findsOneWidget);
    await tester.tap(find.text('Scan another workout'));
    expect(c.calls, ['reset']);
  });
}
