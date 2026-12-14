import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/labs/application/labs_providers.dart';
import 'package:herculex/features/labs/data/labs_repository.dart';
import 'package:herculex/features/labs/domain/labs_engine.dart';
import 'package:herculex/features/labs/domain/labs_experiment_templates.dart';
import 'package:herculex/features/labs/domain/labs_models.dart';
import 'package:herculex/features/labs/presentation/labs_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';

LabsFinding _finding(LabsCategory category) => LabsFinding(
  id: category.name,
  category: category,
  title: category.label,
  detail: 'detail',
  support: 'support',
  points: const [],
  coverage: 1,
  before: 5.6,
  after: 6.3,
  delta: 0.7,
  unit: 'h',
);

void main() {
  final now = DateTime(2026, 12, 8, 12);

  test('a finding is tested by the template about the same thing', () {
    expect(labsTemplateFor(_finding(LabsCategory.sleep)), 'sleep');
    expect(labsTemplateFor(_finding(LabsCategory.nutrition)), 'protein');
    expect(labsTemplateFor(_finding(LabsCategory.supplements)), isNull);
    for (final t in labsExperimentTemplates.values) {
      expect(labsMetricLabels, contains(t.metric), reason: t.title);
    }
  });

  testWidgets('from a sleep finding the dialog offers a sleep experiment', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final consent = LabsConsent(
      enabled: true,
      categories: {LabsCategory.sleep},
      since: DateTime(2026, 11),
      history: true,
    );
    final repository = LabsRepository(prefs);
    await repository.saveConsent(consent);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(FakeClock(now)),
          labsConsentProvider.overrideWithValue(consent),
          labsRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: LabsFindingView(
            finding: _finding(LabsCategory.sleep),
            snapshot: LabsSnapshot(
              period: LabsPeriod(DateTime(2026, 11), DateTime(2026, 12, 9)),
              generatedAt: now,
              findings: const [],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Test this with an experiment'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Test this with an experiment'));
    await tester.pumpAndSettle();

    expect(find.text('Sleep routine'), findsOneWidget);
    expect(find.text('Meaningful change (h)'), findsOneWidget);
    expect(find.textContaining('Rest duration'), findsNothing);

    final fields = find.byType(TextField);
    expect(
      tester.getTopLeft(fields.at(2)).dy,
      greaterThan(tester.getBottomLeft(fields.at(1)).dy + 8),
      reason: 'a floating label must not collide with the field above',
    );

    await tester.enterText(fields.at(0), 'bed at 00:30');
    await tester.enterText(fields.at(1), 'bed at 23:00');
    await tester.enterText(fields.at(2), '0,75');
    await tester.tap(find.text('Start experiment'));
    await tester.pumpAndSettle();

    final e = repository.records('experiment').single;
    expect(e['metric'], 'sleep_hours');
    expect(e['unit'], 'h');
    expect(e['direction'], 'increase');
    expect(e['target'], 0.75);
    expect(
      (e['protocol'] as String).toLowerCase(),
      allOf(isNot(contains('baseline')), isNot(contains('deviation'))),
    );
  });
}
