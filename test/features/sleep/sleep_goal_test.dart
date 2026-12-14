import 'package:drift/drift.dart' hide isNull;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/preferences/pref_value_codec.dart';
import 'package:herculex/data/sync/preferences/synced_preferences_bridge.dart';
import 'package:herculex/data/sync/preferences/syncing_shared_preferences.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_goal_sheet.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_debt_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_gradient_trend_chart.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

const _key = 'sleep_goal_hours_v1';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

ProviderContainer _container(SharedPreferences prefs) {
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('sleep goal', () {
    test('sleep goal defaults to 8 hours', () async {
      final container = _container(await _prefs());

      expect(container.read(sleepTargetHoursProvider), 8.0);
    });

    test('sleep goal survives a new provider container', () async {
      final prefs = await _prefs();
      await _container(prefs).read(sleepTargetHoursProvider.notifier).set(7.25);

      expect(_container(prefs).read(sleepTargetHoursProvider), 7.25);
      expect(prefs.getDouble(_key), 7.25);
    });

    test('sleep goal clamps to 5–11 hours', () async {
      final prefs = await _prefs();
      final container = _container(prefs);
      final goal = container.read(sleepTargetHoursProvider.notifier);

      await goal.set(12);
      expect(container.read(sleepTargetHoursProvider), 11.0);
      expect(prefs.getDouble(_key), 11.0);

      await goal.set(2);
      expect(container.read(sleepTargetHoursProvider), 5.0);
      expect(prefs.getDouble(_key), 5.0);
    });

    test('sleep goal moves in quarter hours', () async {
      final container = _container(await _prefs());

      await container.read(sleepTargetHoursProvider.notifier).set(7.9);

      expect(container.read(sleepTargetHoursProvider), 8.0);
    });

    test('a stored goal outside the range is read inside it', () async {
      final container = _container(await _prefs({_key: 14.0}));

      expect(container.read(sleepTargetHoursProvider), 11.0);
    });

    // The web build cannot tell 9.0 from 9, so a whole-hour goal set there
    // reaches the phone as an int.
    test('a whole-hour goal that synced as an int is still read', () async {
      final container = _container(await _prefs({_key: 9}));

      expect(container.read(sleepTargetHoursProvider), 9.0);
    });

    test('sleep goal syncs across devices', () {
      expect(SyncedPreferenceKeys.isSynced(_key), isTrue);
    });

    test('a goal arriving from sync shows without a restart', () async {
      final prefs = SyncingSharedPreferences(await _prefs());
      final db = await openTestDatabase();
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);
      final goal = container.listen(sleepTargetHoursProvider, (_, _) {});
      expect(goal.read(), 8.0);

      final bridge = container.read(syncedPreferencesBridgeProvider)!;
      bridge.attach('user-1');
      // What a pull leaves behind: the row, and no outbox echo for it.
      await db.transaction(() async {
        await db
            .into(db.userPreferences)
            .insert(
              UserPreferencesCompanion.insert(
                prefKey: _key,
                valueJson: PrefValueCodec.encode(9.25),
                syncUuid: Value(
                  SyncedPreferencesBridge.syncUuidFor('user-1', _key),
                ),
              ),
            );
        await db.delete(db.pendingSyncOps).go();
      });
      await pumpEventQueue();
      await bridge.flush();
      await pumpEventQueue();

      expect(goal.read(), 9.25);
    });
  });

  group('lifting readiness', () {
    late AppDatabase db;
    late ProviderContainer container;

    setUp(() async {
      db = await openTestDatabase();
      container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(await _prefs()),
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 8, 12))),
        ],
      );
    });
    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test('measures debt against the goal', () async {
      await db
          .into(db.healthSamples)
          .insert(
            HealthSamplesCompanion.insert(
              dateIso: '2026-12-08',
              kind: 'sleep_hours',
              value: 7.5,
            ),
          );
      container.listen(todayWeightliftingImpactProvider, (_, _) {});
      await container.read(todaySleepProvider.future);
      expect(
        container.read(todayWeightliftingImpactProvider)?.readinessLevel,
        LiftingReadinessLevel.normal,
      );

      await container.read(sleepTargetHoursProvider.notifier).set(10);

      expect(
        container.read(todayWeightliftingImpactProvider)?.readinessLevel,
        LiftingReadinessLevel.cautious,
      );
    });

    // No night, no suggestion: a short goal must not read as a short night,
    // and nothing may claim full capacity from an empty page.
    test('with no night recorded there is no suggestion at all', () async {
      container.listen(todayWeightliftingImpactProvider, (_, _) {});
      await container.read(todaySleepProvider.future);

      expect(container.read(todayWeightliftingImpactProvider), isNull);

      await container.read(sleepTargetHoursProvider.notifier).set(5);

      expect(container.read(todayWeightliftingImpactProvider), isNull);
    });
  });

  group('goal sheet', () {
    late SharedPreferences prefs;

    setUp(() async => prefs = await _prefs());

    Future<void> pump(WidgetTester tester, Widget child) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(home: Scaffold(body: child)),
        ),
      );
      await tester.pumpAndSettle();
    }

    Widget debtCard() => Consumer(
      builder: (context, ref, _) => SingleChildScrollView(
        child: SleepDebtCard(
          debt: const SleepDebtResult(
            debtHours: 0,
            debtHoursWeekAgo: 0,
            series: [],
            missingNights: 0,
          ),
          week: const [],
          goalHours: ref.watch(sleepTargetHoursProvider),
          onEditGoal: () => SleepGoalSheet.show(context),
        ),
      ),
    );

    Widget opener({double? freeDayAverageHours}) => Builder(
      builder: (context) => TextButton(
        onPressed: () => SleepGoalSheet.show(
          context,
          freeDayAverageHours: freeDayAverageHours,
        ),
        child: const Text('open'),
      ),
    );

    testWidgets('tapping the target opens the goal sheet', (tester) async {
      await pump(tester, debtCard());
      expect(find.byType(SleepGoalSheet), findsNothing);

      await tester.tap(find.text('Goal: 8h'));
      await tester.pumpAndSettle();

      expect(find.byType(SleepGoalSheet), findsOneWidget);
      expect(find.text('Sleep goal'), findsOneWidget);
      expect(find.textContaining('free days'), findsNothing);
    });

    testWidgets('saving stores the picked goal and the card shows it', (
      tester,
    ) async {
      await pump(tester, debtCard());
      await tester.tap(find.text('Goal: 8h'));
      await tester.pumpAndSettle();

      final slider = tester.widget<Slider>(find.byType(Slider));
      expect((slider.min, slider.max, slider.divisions), (5.0, 11.0, 24));
      slider.onChanged!(7.25);
      await tester.pump();
      expect(find.text('7h 15m'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.byType(SleepGoalSheet), findsNothing);
      expect(find.text('Goal: 7h 15m'), findsOneWidget);
      expect(prefs.getDouble(_key), 7.25);
    });

    testWidgets('closing the sheet without saving keeps the goal', (
      tester,
    ) async {
      await pump(tester, debtCard());
      await tester.tap(find.text('Goal: 8h'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Slider), const Offset(600, 0));
      await tester.pump();
      expect(find.text('11h'), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.byType(SleepGoalSheet), findsNothing);
      expect(find.text('Goal: 8h'), findsOneWidget);
      expect(prefs.containsKey(_key), isFalse);
    });

    testWidgets('saving an untouched sheet writes nothing', (tester) async {
      await pump(tester, opener());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.byType(SleepGoalSheet), findsNothing);
      expect(prefs.containsKey(_key), isFalse);
    });

    testWidgets('shows the free-day average when it is known', (tester) async {
      await pump(tester, opener(freeDayAverageHours: 8.4));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(
        find.text('On free days (Saturday and Sunday) you average 8h 24m.'),
        findsOneWidget,
      );
    });
  });

  group('goal wording', () {
    test('durations read as hours and minutes', () {
      expect(formatSleepDuration(8), '8h');
      expect(formatSleepDuration(7.25), '7h 15m');
      expect(formatSleepDuration(7.999), '8h');
    });

    testWidgets('the trend shows a half-hour goal in words and as a line', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SleepGradientTrendChart(
              history: [
                SleepRecord.fromHours(dateIso: '2026-12-08', totalHours: 7),
              ],
              targetHours: 7.5,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Goal 7h 30m'), findsOneWidget);
      final chart = tester.widget<LineChart>(find.byType(LineChart));
      expect(chart.data.extraLinesData.horizontalLines.single.y, 7.5);
    });

    testWidgets('the trend has room above the longest goal line', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SleepGradientTrendChart(
              history: [
                SleepRecord.fromHours(dateIso: '2026-12-08', totalHours: 6),
              ],
              targetHours: SleepGoalController.maxHours,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // fl_chart leaves out a line outside minY..maxY without a word.
      final chart = tester.widget<LineChart>(find.byType(LineChart));
      expect(
        chart.data.maxY,
        greaterThanOrEqualTo(SleepGoalController.maxHours + 0.5),
      );
    });
  });
}
