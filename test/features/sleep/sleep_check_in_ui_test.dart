import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/data/sleep_check_in_repository.dart';
import 'package:herculex/features/sleep/data/sleep_tags_repository.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/domain/sleep_tag.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_check_in_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fixed_sleep_day.dart';

const _night = '2026-12-14';

final _record = SleepRecord(dateIso: _night, totalHours: 7.2);

const _goodNight = SleepRecoveryScore(
  score: 82,
  category: SleepRecoveryCategory.prime,
  title: 'Good night',
  description: 'A solid night. Train as planned.',
);

void main() {
  late SharedPreferences prefs;
  late ProviderContainer container;

  Future<void> pump(WidgetTester tester, {SleepRecord? record}) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 14, 9))),
        fixedSleepDayAt(DateTime(2026, 12, 14, 9)),
        sleepRecordForNightProvider(
          _night,
        ).overrideWith((ref) => Stream.value(record)),
        sleepScoreProvider(_record).overrideWithValue(_goodNight),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(body: SleepCheckInCard(night: _night)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openSheet(WidgetTester tester, {SleepRecord? record}) async {
    await pump(tester, record: record);
    await tester.tap(find.text('How did you sleep?'));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  SleepCheckIn? saved() => SleepCheckInRepository(prefs).forDate(_night);

  testWidgets('the card asks until the morning is rated', (tester) async {
    await pump(tester);
    expect(find.text('How did you sleep?'), findsOneWidget);

    await container
        .read(sleepCheckInRepositoryProvider)
        .saveMood(_night, SleepMood.good, DateTime(2026, 12, 14, 9));
    await tester.pumpAndSettle();
    expect(find.text('How did you sleep?'), findsNothing);
  });

  testWidgets('the card stays small where its parent offers more room', (
    tester,
  ) async {
    await pump(tester);

    expect(tester.getSize(find.byType(GlassContainer)).height, lessThan(120));
  });

  testWidgets('pick a face, save, and see it against the watch', (
    tester,
  ) async {
    await openSheet(tester, record: _record);
    expect(
      find.textContaining('Your watch: 7h 12m · Good night'),
      findsOneWidget,
    );

    final button = find.widgetWithText(FilledButton, 'Pick a face to save');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);

    await tapText(tester, 'Poor');
    await tapText(tester, 'Groggy');
    await tapText(tester, 'Screens in bed');
    await tester.enterText(find.byType(TextField), '  dreamt a lot ');
    await tapText(tester, 'Save');

    expect(find.text('Felt worse than it measured'), findsOneWidget);
    expect(saved()!.mood, SleepMood.poor);
    expect(saved()!.feelings, {MorningFeeling.groggy});
    expect(saved()!.note, 'dreamt a lot');
    expect(SleepTagsRepository(prefs).tagsFor(_night), {SleepTag.screens});
  });

  testWidgets('a rating far from the watch is not called agreement', (
    tester,
  ) async {
    await openSheet(tester, record: _record);
    await tapText(tester, 'Okay');
    await tapText(tester, 'Save');

    expect(find.text('Felt worse than it measured'), findsOneWidget);
    expect(find.textContaining('scored the night higher'), findsOneWidget);
    // The bar is drawn at the number the sentence compares.
    expect(
      tester
          .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
          .map((b) => b.widthFactor),
      containsAll([0.5, 0.82]),
    );
  });

  testWidgets('without a night from the watch there is no comparison', (
    tester,
  ) async {
    await openSheet(tester);
    await tapText(tester, 'Great');
    await tapText(tester, 'Save');

    expect(find.text('Saved'), findsOneWidget);
    expect(find.textContaining('watch said'), findsNothing);
    expect(find.text('Feeling and data agree'), findsNothing);
    expect(saved()!.mood, SleepMood.great);
    expect(saved()!.note, isNull);
  });

  testWidgets('the answer can be changed, and evening tags are kept', (
    tester,
  ) async {
    await pump(tester, record: _record);
    await container.read(sleepTagsRepositoryProvider).setTags(_night, {
      SleepTag.alcohol,
    });
    await tester.tap(find.text('How did you sleep?'));
    await tester.pumpAndSettle();

    await tapText(tester, 'Good');
    await tapText(tester, 'Save');
    expect(find.text('Feeling and data agree'), findsOneWidget);
    await tapText(tester, 'Change my answer');
    await tapText(tester, 'Okay');
    await tapText(tester, 'Save');

    expect(saved()!.mood, SleepMood.okay);
    expect(SleepTagsRepository(prefs).tagsFor(_night), {SleepTag.alcohol});
  });

  testWidgets('See last night goes to the sleep tab', (tester) async {
    await openSheet(tester, record: _record);
    await tapText(tester, 'Good');
    await tapText(tester, 'Save');
    await tapText(tester, 'See last night');

    expect(container.read(mainTabIndexProvider), MainTab.sleep.index);
    expect(container.read(selectedSleepDateProvider), DateTime(2026, 12, 14));
    expect(find.text('Saved'), findsNothing);
  });

  testWidgets('skip for today closes the sheet and drops the card', (
    tester,
  ) async {
    await openSheet(tester);
    await tapText(tester, 'Skip for today');

    expect(find.text('How did you sleep?'), findsNothing);
    expect(saved(), isNull);
    expect(SleepCheckInRepository(prefs).isSkipped(_night), isTrue);
  });
}
