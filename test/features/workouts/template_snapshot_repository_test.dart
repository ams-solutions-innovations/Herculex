import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/template_snapshot_repository.dart';
import 'package:herculex/features/workouts/data/template_supersets_repository.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late TemplatesRepository templates;
  late TemplateSnapshotRepository snapshots;
  late int templateId;
  late List<int> ids;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await openTestDatabase();
    templates = TemplatesRepository(db);
    snapshots = TemplateSnapshotRepository(db);
    templateId = (await templates.createTemplate(name: 'Push')).id;
    ids = [
      for (final exerciseId in [1, 2, 3])
        await templates.addExerciseToTemplate(
          templateId: templateId,
          exerciseId: exerciseId,
          targetSets: 2,
        ),
    ];
  });

  tearDown(() => db.close());

  test('nothing edited is the same content', () async {
    final before = await snapshots.take(templateId);
    await templates.markUsed(templateId);
    expect(before.hasSameContentAs(await snapshots.take(templateId)), isTrue);
  });

  test('discarding brings back everything the editor changed', () async {
    final before = await snapshots.take(templateId);

    await templates.removeExerciseFromTemplate(ids[1]);
    await templates.addExerciseToTemplate(
      templateId: templateId,
      exerciseId: 4,
      targetSets: 5,
    );
    await templates.addTemplateSet(templateExerciseId: ids[0]);
    await (db.update(db.templateSets)
          ..where((t) => t.templateExerciseId.equals(ids[2])))
        .write(const TemplateSetsCompanion(targetWeightKg: Value(99)));
    await TemplateSupersetsRepository(
      db,
    ).linkWithNextExercise(templateId, ids[0]);
    await templates.updateTemplate(templateId, name: 'Pull', notes: 'x');
    expect(before.hasSameContentAs(await snapshots.take(templateId)), isFalse);

    await snapshots.restore(before);

    final after = await snapshots.take(templateId);
    expect(after.hasSameContentAs(before), isTrue);
    expect(after.template.notes, before.template.notes);
    expect(await foreignKeyViolations(db), isEmpty);
  });

  test('a row that comes back is a new one for sync', () async {
    final before = await snapshots.take(templateId);
    await templates.removeExerciseFromTemplate(ids[1]);
    await snapshots.restore(before);

    final after = await snapshots.take(templateId);
    String? uuidOf(TemplateSnapshot s, int id) =>
        s.exercises.singleWhere((e) => e.id == id).syncUuid;
    expect(uuidOf(after, ids[1]), isNot(uuidOf(before, ids[1])));
    expect(uuidOf(after, ids[0]), uuidOf(before, ids[0]));
  });

  test('another template is left alone', () async {
    final other = (await templates.createTemplate(name: 'Legs')).id;
    await templates.addExerciseToTemplate(templateId: other, exerciseId: 5);
    final otherBefore = await snapshots.take(other);
    final before = await snapshots.take(templateId);
    await templates.removeExerciseFromTemplate(ids[0]);
    await snapshots.restore(before);
    expect(otherBefore.hasSameContentAs(await snapshots.take(other)), isTrue);
  });
}
