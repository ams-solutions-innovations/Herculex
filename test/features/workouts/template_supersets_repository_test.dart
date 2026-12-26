import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/template_supersets_repository.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late TemplatesRepository templates;
  late TemplateSupersetsRepository supersets;
  late int templateId;
  late List<int> ids;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await openTestDatabase();
    templates = TemplatesRepository(db);
    supersets = TemplateSupersetsRepository(db);
    final template = await templates.createTemplate(name: 'Push');
    templateId = template.id;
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

  Future<List<int?>> groups() async => [
    for (final te in await templates.watchTemplateExercises(templateId).first)
      te.supersetGroup,
  ];

  test('linking two neighbours gives them the same group', () async {
    await supersets.linkWithNextExercise(templateId, ids[0]);
    final g = await groups();
    expect(g[0], isNotNull);
    expect(g[1], g[0]);
    expect(g[2], isNull);
  });

  test(
    'a third exercise joins, and cutting the link splits it again',
    () async {
      await supersets.linkWithNextExercise(templateId, ids[0]);
      await supersets.linkWithNextExercise(templateId, ids[1]);
      final all = await groups();
      expect(all.toSet(), hasLength(1));

      await supersets.unlinkFromNextExercise(templateId, ids[1]);
      final split = await groups();
      expect(split[0], isNotNull);
      expect(split[1], split[0]);
      expect(split[2], isNull);

      await supersets.unlinkFromNextExercise(templateId, ids[0]);
      expect(await groups(), [null, null, null]);
    },
  );

  test('says whether the link was made', () async {
    expect(await supersets.linkWithNextExercise(templateId, ids[0]), isTrue);
    expect(await supersets.linkWithNextExercise(templateId, ids[2]), isFalse);
  });

  test('the group carries over when the template is started', () async {
    await supersets.linkWithNextExercise(templateId, ids[0]);

    final sessionId = await templates.startSessionFromTemplate(templateId);
    final rows = await (db.select(
      db.workoutExercises,
    )..where((t) => t.sessionId.equals(sessionId))).get();
    final grouped = rows.where((r) => r.supersetGroup != null).toList();
    expect(grouped, hasLength(2));
    expect(grouped[0].supersetGroup, grouped[1].supersetGroup);
  });
}
