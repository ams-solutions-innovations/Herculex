import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/nutrition/application/alcohol_day_provider.dart';
import 'package:herculex/features/nutrition/domain/alcohol_day_summary.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/data/sleep_check_in_repository.dart';
import 'package:herculex/features/sleep/data/sleep_tags_repository.dart';
import 'package:herculex/features/sleep/domain/sleep_tag.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_check_in_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';

const _night = '2026-12-14';
final _evening = DateTime(2026, 12, 13);

const _twoBeers = AlcoholDaySummary(
  grams: 28,
  kcal: 300,
  names: ['Beer'],
  goalKcal: 2000,
);

void main() {
  late SharedPreferences prefs;

  Future<ProviderContainer> open(
    WidgetTester tester, {
    AlcoholDaySummary summary = _twoBeers,
    Map<String, Object> stored = const {},
  }) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(stored);
    prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 14, 9))),
        alcoholDayProvider(_evening).overrideWith((ref) async => summary),
        sleepRecordForNightProvider(
          _night,
        ).overrideWith((ref) => Stream.value(null)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => SleepCheckInSheet.show(context, night: _night),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('alcohol in last evening\'s log is preselected with a note and '
      'the coach line', (tester) async {
    await open(tester);

    expect(find.byKey(const ValueKey('alcohol-coach-card')), findsOneWidget);
    expect(find.textContaining('2 drinks · ~300 kcal'), findsWidgets);
    expect(find.textContaining('15% of your 2000 kcal goal'), findsOneWidget);

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '2 drinks · ~300 kcal (Beer)');
  });

  testWidgets('the user can untick Alcohol and the save respects it', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Okay').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Alcohol'));
    await tester.tap(find.text('Alcohol'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(SleepTagsRepository(prefs).tagsFor(_night), isEmpty);
  });

  testWidgets('left ticked, saving stores the tag', (tester) async {
    await open(tester);
    await tester.tap(find.text('Okay').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(SleepTagsRepository(prefs).tagsFor(_night), {SleepTag.alcohol});
  });

  testWidgets('a night already answered is not overwritten', (tester) async {
    await open(
      tester,
      stored: {'${SleepTagsRepository.keyPrefix}$_night': SleepTag.stress.id},
    );
    await tester.tap(find.text('Okay').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(SleepTagsRepository(prefs).tagsFor(_night), {SleepTag.stress});
    expect(SleepCheckInRepository(prefs).forDate(_night)?.note, isNull);
  });

  testWidgets('an evening without drinks leaves the form alone', (
    tester,
  ) async {
    await open(tester, summary: AlcoholDaySummary.none);
    expect(find.byKey(const ValueKey('alcohol-coach-card')), findsNothing);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, isEmpty);
  });
}
