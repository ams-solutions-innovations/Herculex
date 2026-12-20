import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/core/storage/local_photo_store.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/measurements/application/log_bodyweight.dart';
import 'package:herculex/features/measurements/data/measurements_repository.dart';
import 'package:herculex/features/measurements/domain/weigh_in.dart';
import 'package:herculex/features/measurements/presentation/weigh_in_extras.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

Uint8List _jpeg() {
  final image = img.Image(width: 16, height: 16);
  img.fill(image, color: img.ColorRgb8(90, 90, 90));
  return Uint8List.fromList(img.encodeJpg(image));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime(2026, 12, 7, 8, 30);
  late AppDatabase db;
  late MeasurementsRepository repo;
  late Directory docs;
  late Directory picked;

  setUp(() async {
    db = await openTestDatabase();
    repo = MeasurementsRepository(db);
    docs = await Directory.systemTemp.createTemp('hx_weigh_in_docs_');
    picked = await Directory.systemTemp.createTemp('hx_weigh_in_picked_');
    LocalPhotoStore.setDocumentsDirectoryForTesting(docs);
  });

  tearDown(() async {
    LocalPhotoStore.setDocumentsDirectoryForTesting(null);
    await db.close();
    for (final d in [docs, picked]) {
      if (d.existsSync()) d.deleteSync(recursive: true);
    }
  });

  /// A photo as image_picker leaves it, in the temp folder.
  String pickedPhoto(String name) {
    final file = File(p.join(picked.path, name))..writeAsBytesSync(_jpeg());
    return file.path;
  }

  Future<WeighInSaveResult> log(WidgetTester tester, WeighInInput input) async {
    late WidgetRef widgetRef;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(FakeClock(now)),
          platformCapabilitiesProvider.overrideWithValue(
            const PlatformCapabilities.web(),
          ),
          measurementsRepositoryProvider.overrideWithValue(repo),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            widgetRef = ref;
            return const SizedBox();
          },
        ),
      ),
    );
    return (await tester.runAsync(() => logBodyweight(widgetRef, input)))!;
  }

  Future<List<ProgressPhotoData>> allPhotoRows(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.progressPhotos).get()))!;

  testWidgets('a weigh-in with both photos stores a scale photo and a front '
      'photo for that day', (tester) async {
    final result = await log(
      tester,
      WeighInInput(
        kg: 82.4,
        measuredAt: now,
        scalePhotoPath: pickedPhoto('scale.jpg'),
        bodyPhotoPath: pickedPhoto('body.jpg'),
      ),
    );

    expect(result.photosFailed, 0);
    final rows = await allPhotoRows(tester);
    expect(rows.map((r) => (r.dateIso, r.pose, r.notes)).toSet(), {
      ('2026-12-07', 'scale', 'weigh-in'),
      ('2026-12-07', 'front', 'weigh-in'),
    });
    for (final row in rows) {
      expect(LocalPhotoStore.resolveSync(row.filePath).existsSync(), isTrue);
    }
  });

  testWidgets('the body photo keeps the pose that was chosen', (tester) async {
    await log(
      tester,
      WeighInInput(
        kg: 82.4,
        measuredAt: now,
        bodyPhotoPath: pickedPhoto('body.jpg'),
        bodyPose: 'side',
      ),
    );

    expect((await allPhotoRows(tester)).single.pose, 'side');
  });

  testWidgets('recent photos for AI never include scale photos', (
    tester,
  ) async {
    await log(
      tester,
      WeighInInput(
        kg: 82.4,
        measuredAt: now,
        scalePhotoPath: pickedPhoto('scale.jpg'),
        bodyPhotoPath: pickedPhoto('body.jpg'),
      ),
    );

    final recent = (await tester.runAsync(() => repo.getRecentPhotos()))!;
    expect(recent.map((r) => r.pose), ['front']);
  });

  testWidgets('the gallery without a pose leaves out scale photos', (
    tester,
  ) async {
    await log(
      tester,
      WeighInInput(
        kg: 82.4,
        measuredAt: now,
        scalePhotoPath: pickedPhoto('scale.jpg'),
        bodyPhotoPath: pickedPhoto('body.jpg'),
      ),
    );

    final all = (await tester.runAsync(() => repo.watchPhotos().first))!;
    expect(all.map((r) => r.pose), ['front']);
    final scale = (await tester.runAsync(
      () => repo.watchPhotos(pose: MeasurementsRepository.scalePose).first,
    ))!;
    expect(scale, hasLength(1));
  });

  testWidgets('a second scale photo the same day replaces the first', (
    tester,
  ) async {
    await log(
      tester,
      WeighInInput(
        kg: 82.4,
        measuredAt: now,
        scalePhotoPath: pickedPhoto('one.jpg'),
      ),
    );
    final first = (await allPhotoRows(tester)).single;

    await log(
      tester,
      WeighInInput(
        kg: 82.0,
        measuredAt: now,
        scalePhotoPath: pickedPhoto('two.jpg'),
      ),
    );

    final rows = await allPhotoRows(tester);
    expect(rows, hasLength(1));
    expect(rows.single.filePath, isNot(first.filePath));
    expect(LocalPhotoStore.resolveSync(first.filePath).existsSync(), isFalse);
    expect(
      LocalPhotoStore.resolveSync(rows.single.filePath).existsSync(),
      isTrue,
    );
    final paths = (await tester.runAsync(
      () => repo.watchScalePhotoPaths().first,
    ))!;
    expect(paths, {'2026-12-07': rows.single.filePath});
  });

  testWidgets('deleting a weigh-in deletes its scale photo and keeps the body '
      'photo', (tester) async {
    await log(
      tester,
      WeighInInput(
        kg: 82.4,
        measuredAt: now,
        scalePhotoPath: pickedPhoto('scale.jpg'),
        bodyPhotoPath: pickedPhoto('body.jpg'),
      ),
    );
    final before = await allPhotoRows(tester);
    final scale = before.singleWhere((r) => r.pose == 'scale');
    final body = before.singleWhere((r) => r.pose == 'front');
    final id = (await tester.runAsync(
      () => db.select(db.bodyMeasurements).getSingle(),
    ))!.id;

    await tester.runAsync(() => repo.deleteMeasurement(id));

    final after = await allPhotoRows(tester);
    expect(after.map((r) => r.pose), ['front']);
    expect(LocalPhotoStore.resolveSync(scale.filePath).existsSync(), isFalse);
    expect(LocalPhotoStore.resolveSync(body.filePath).existsSync(), isTrue);
  });

  testWidgets('a failing photo save keeps the weigh-in and reports it', (
    tester,
  ) async {
    final result = await log(
      tester,
      WeighInInput(
        kg: 82.4,
        measuredAt: now,
        scalePhotoPath: p.join(picked.path, 'does-not-exist.jpg'),
        bodyPhotoPath: pickedPhoto('body.jpg'),
      ),
    );

    expect(result.photosFailed, 1);
    final weights = (await tester.runAsync(
      () => db.select(db.bodyMeasurements).get(),
    ))!;
    expect(weights.single.value, 82.4);
    expect((await allPhotoRows(tester)).map((r) => r.pose), ['front']);
  });

  group('the photo slots', () {
    Future<WeighInExtrasController> pumpExtras(
      WidgetTester tester, {
      required List<String?> picks,
    }) async {
      final controller = WeighInExtrasController(now);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: WeighInExtras(
                  controller: controller,
                  now: () => now,
                  pickPhoto: (_) async => picks.removeAt(0),
                ),
              ),
            ),
          ),
        ),
      );
      return controller;
    }

    testWidgets('each photo action is centred below its heading', (
      tester,
    ) async {
      await pumpExtras(tester, picks: []);
      for (final (index, label) in ['Scale', 'Body'].indexed) {
        final heading = tester.getCenter(find.text(label));
        final icon = tester.getRect(
          find.byIcon(Icons.add_a_photo_outlined).at(index),
        );
        final text = tester.getRect(find.text('Add photo').at(index));
        expect((icon.left + text.right) / 2, closeTo(heading.dx, 1));
        expect(icon.center.dy, closeTo(text.center.dy, 1));
      }
    });

    testWidgets('start empty; Add photo fills a slot and its remove button '
        'clears it', (tester) async {
      final controller = await pumpExtras(
        tester,
        picks: [pickedPhoto('scale.jpg')],
      );
      expect(find.text('Add photo'), findsNWidgets(2));
      expect(find.text('Front'), findsNothing);

      await tester.tap(find.text('Add photo').first);
      await tester.pump();
      expect(controller.scalePhotoPath, isNotNull);
      expect(find.text('Add photo'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove Scale photo'));
      await tester.pump();
      expect(controller.scalePhotoPath, isNull);
      expect(find.text('Add photo'), findsNWidgets(2));
    });

    testWidgets('a body photo offers Front, Side and Back, Front first', (
      tester,
    ) async {
      final controller = await pumpExtras(
        tester,
        picks: [pickedPhoto('body.jpg')],
      );

      await tester.tap(find.text('Add photo').last);
      await tester.pump();
      expect(find.text('Front'), findsOneWidget);
      expect(controller.bodyPose, 'front');

      await tester.tap(find.text('Side'));
      await tester.pump();
      expect(controller.bodyPose, 'side');
      expect(controller.toInput(80).bodyPose, 'side');
    });

    testWidgets('a cancelled pick changes nothing', (tester) async {
      final controller = await pumpExtras(tester, picks: [null]);

      await tester.tap(find.text('Add photo').first);
      await tester.pump();

      expect(controller.scalePhotoPath, isNull);
      expect(find.text('Add photo'), findsNWidgets(2));
    });
  });
}
