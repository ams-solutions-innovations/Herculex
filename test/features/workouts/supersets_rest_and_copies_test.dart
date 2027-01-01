import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late WorkoutsRepository workouts;
  late TemplatesRepository templates;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await openTestDatabase();
    workouts = WorkoutsRepository(db, const SystemClock());
    templates = TemplatesRepository(db);
  });

  tearDown(() => db.close());

  group('linking in a running workout', () {
    late int session;
    late List<int> ids;

    setUp(() async {
      session = await workouts.startSession();
      ids = [
        for (final exercise in [1, 2, 3, 4])
          await workouts.addExerciseToSession(
            sessionId: session,
            exerciseId: exercise,
          ),
      ];
    });

    Future<List<WorkoutExerciseData>> rows() =>
        workouts.watchSessionExercises(session).first;
    Future<void> link(int from, int to) => workouts.linkWorkoutExercises(
      sessionId: session,
      sourceWorkoutExerciseId: ids[from],
      targetWorkoutExerciseId: ids[to],
    );

    test('partners end up next to each other', () async {
      await link(0, 2);
      final now = await rows();
      expect(now.map((e) => e.id), [ids[0], ids[2], ids[1], ids[3]]);
      expect(now.map((e) => e.orderIndex), [0, 1, 2, 3]);
      expect(now[1].supersetGroup, now[0].supersetGroup);
      expect(now[2].supersetGroup, isNull);
    });

    test('linking two supersets leaves nobody behind', () async {
      await link(0, 1);
      await link(2, 3);
      await link(0, 2);
      expect((await rows()).map((e) => e.supersetGroup).toSet(), hasLength(1));
    });

    test('a partner left alone is no longer a superset', () async {
      await link(0, 1);
      await workouts.unlinkWorkoutExercise(ids[0]);
      expect((await rows()).map((e) => e.supersetGroup), everyElement(isNull));
    });
  });

  test('a duplicate has everything and changes on its own', () async {
    final push = await templates.createTemplate(name: 'Push', notes: 'Slow');
    final first = await templates.addExerciseToTemplate(
      templateId: push.id,
      exerciseId: 1,
      targetSets: 2,
      targetRestSeconds: 45,
    );
    await templates.addExerciseToTemplate(
      templateId: push.id,
      exerciseId: 2,
      targetSets: 3,
    );
    final sets = await templates.getTemplateSets(first);
    await templates.updateTemplateSet(sets.first.id, targetWeightKg: 80);

    final copy = await templates.duplicateTemplate(push.id);
    final again = await templates.duplicateTemplate(push.id);

    expect(copy.name, 'Push copy');
    expect(again.name, 'Push copy 2');
    expect(copy.notes, 'Slow');
    final copied = await templates.watchTemplateExercises(copy.id).first;
    expect(copied.map((e) => e.exerciseId), [1, 2]);
    expect(copied.first.targetRestSeconds, 45);
    final copiedSets = await templates.watchTemplateSets(copied.first.id).first;
    expect(copiedSets, hasLength(2));
    expect(copiedSets.first.targetWeightKg, 80);

    await templates.updateTemplateSet(copiedSets.first.id, targetWeightKg: 60);
    final original = await templates.watchTemplateSets(first).first;
    expect(original.first.targetWeightKg, 80);
  });
}
