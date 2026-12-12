import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/fasting/domain/food_free_window.dart';
import 'package:herculex/features/fasting/presentation/widgets/food_free_window_rows.dart';
import 'package:herculex/features/measurements/application/weigh_in_providers.dart';
import 'package:herculex/features/measurements/domain/weigh_in_context.dart';
import 'package:herculex/features/measurements/presentation/weigh_in_context_label.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

DateTime d7(int h, int m) => DateTime(2026, 12, 7, h, m);
DateTime d8(int h, int m) => DateTime(2026, 12, 8, h, m);

WeighInContext assess({
  required DateTime at,
  List<DateTime> meals = const [],
  bool untimedNearby = false,
  List<FastSpan> fasts = const [],
}) => assessWeighIn(
  measuredAt: at,
  timedMeals: meals,
  hasUntimedFoodNearby: untimedNearby,
  fasts: fasts,
  now: d8(20, 0),
);

void main() {
  test('the founder example reads as one story', () {
    final ctx = assess(
      at: d8(14, 0),
      meals: [d7(18, 45), d8(18, 0)],
      fasts: [(start: d7(19, 0), end: d8(15, 0))],
    );

    expect(ctx.state, WeighInState.fasted);
    expect(ctx.intoFast, const Duration(hours: 19));
  });

  test('a weigh-in 3 h after a timed meal is fed', () {
    final ctx = assess(at: d8(14, 0), meals: [d8(11, 0)]);

    expect(ctx.state, WeighInState.fed);
    expect(ctx.sinceLastMeal, const Duration(hours: 3));
  });

  test('11 h after the last timed meal with no untimed food is fasted', () {
    final ctx = assess(at: d8(7, 15), meals: [d7(20, 15)]);

    expect(ctx.state, WeighInState.fasted);
    expect(ctx.sinceLastMeal, const Duration(hours: 11));
  });

  test('exactly 8 h after the last meal counts as fasted', () {
    expect(assess(at: d8(7, 0), meals: [d7(23, 0)]).state, WeighInState.fasted);
    expect(assess(at: d8(6, 59), meals: [d7(23, 0)]).state, WeighInState.fed);
  });

  test('untimed food that day or the day before makes it unknown', () {
    final ctx = assess(at: d8(7, 15), meals: [d7(20, 15)], untimedNearby: true);

    expect(ctx.state, WeighInState.unknown);
  });

  test('untimed food does not hide a recent timed meal', () {
    final ctx = assess(at: d8(14, 0), meals: [d8(12, 0)], untimedNearby: true);

    expect(ctx.state, WeighInState.fed);
  });

  test('no timed meal in 24 h and no fast is unknown', () {
    expect(assess(at: d8(14, 0)).state, WeighInState.unknown);
    expect(
      assess(at: d8(14, 0), meals: [d7(13, 59)]).state,
      WeighInState.unknown,
    );
  });

  test('a meal after the weigh-in does not count', () {
    final ctx = assess(at: d8(14, 0), meals: [d8(15, 0)]);

    expect(ctx.state, WeighInState.unknown);
  });

  test('a running fast covers a weigh-in made since it started', () {
    final ctx = assess(at: d8(10, 0), fasts: [(start: d7(19, 0), end: null)]);

    expect(ctx.state, WeighInState.fasted);
    expect(ctx.intoFast, const Duration(hours: 15));
  });

  test('a weigh-in the minute a fast ends is outside it', () {
    final ctx = assess(
      at: d8(15, 0),
      meals: [d8(12, 0)],
      fasts: [(start: d7(19, 0), end: d8(15, 0))],
    );

    expect(ctx.state, WeighInState.fed);
  });

  group('label text', () {
    test('fasted inside a fast', () {
      expect(
        weighInLabelText(
          '14:00',
          const WeighInContext(
            state: WeighInState.fasted,
            intoFast: Duration(hours: 19, minutes: 20),
          ),
        ),
        '14:00 · Fasted · 19 h into your fast',
      );
    });

    test('fasted by the gap since food', () {
      expect(
        weighInLabelText(
          '07:12',
          const WeighInContext(
            state: WeighInState.fasted,
            sinceLastMeal: Duration(hours: 11),
          ),
        ),
        '07:12 · Fasted · 11 h since food',
      );
    });

    test('fed', () {
      expect(
        weighInLabelText(
          '18:40',
          const WeighInContext(
            state: WeighInState.fed,
            sinceLastMeal: Duration(hours: 2, minutes: 10),
          ),
        ),
        '18:40 · 2 h after food',
      );
      expect(
        weighInLabelText(
          '18:40',
          const WeighInContext(
            state: WeighInState.fed,
            sinceLastMeal: Duration(minutes: 40),
          ),
        ),
        '18:40 · 40 min after food',
      );
    });

    test('unknown is the time only', () {
      expect(
        weighInLabelText('09:00', const WeighInContext.unknown()),
        '09:00',
      );
    });
  });

  group('from the stored fasts and meals', () {
    late AppDatabase db;
    late ProviderContainer container;

    setUp(() async {
      db = await openTestDatabase();
      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(FakeClock(d8(20, 0))),
        ],
      );
    });
    tearDown(() async {
      container.dispose();
      await db.close();
    });

    Future<void> meal(DateTime at, {bool timed = true}) => container
        .read(nutritionRepositoryProvider)
        .logQuickAdd(
          date: DateTime(at.year, at.month, at.day),
          kcal: 400,
          mealKey: 'dinner',
          eatenAt: timed ? at : null,
        );

    Future<void> founderFast() => container
        .read(fastingRepositoryProvider)
        .insertCompletedSession(
          startedAt: d7(19, 0),
          endedAt: d8(15, 0),
          targetSeconds: 20 * 3600,
        );

    test('the founder example reads as one story', () async {
      await meal(d7(18, 45));
      await meal(d8(18, 0));
      await founderFast();

      final ctx = await container.read(
        weighInContextProvider(d8(14, 0)).future,
      );
      expect(ctx.state, WeighInState.fasted);
      expect(ctx.intoFast, const Duration(hours: 19));

      final window = await container.read(
        foodFreeWindowProvider((start: d7(19, 0), end: d8(15, 0))).future,
      );
      expect(window.withoutFood, const Duration(hours: 23, minutes: 15));
      expect(window.loggedFast, const Duration(hours: 20));
    });

    test('untimed food that day makes a long gap unknown', () async {
      await meal(d7(20, 15));
      await meal(d8(6, 0), timed: false);

      final ctx = await container.read(
        weighInContextProvider(d8(7, 15)).future,
      );
      expect(ctx.state, WeighInState.unknown);
    });

    test('a timed meal 11 h before with no untimed food is fasted', () async {
      await meal(d7(20, 15));

      final ctx = await container.read(
        weighInContextProvider(d8(7, 15)).future,
      );
      expect(ctx.state, WeighInState.fasted);
      expect(ctx.sinceLastMeal, const Duration(hours: 11));
    });

    Future<void> pumpUnder(WidgetTester tester, Widget child) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: child)),
          ),
        ),
      );
    }

    testWidgets('a bodyweight row without a time shows no context', (
      tester,
    ) async {
      await pumpUnder(tester, const WeighInContextLabel(measuredAt: null));

      expect(find.byType(Text), findsNothing);
    });

    testWidgets('a bodyweight row with a time shows it with its context', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await meal(d7(18, 45));
        await founderFast();
        final sub = container.listen(
          weighInContextProvider(d8(14, 0)),
          (_, _) {},
        );
        addTearDown(sub.close);
        await container.read(weighInContextProvider(d8(14, 0)).future);
      });
      await pumpUnder(tester, WeighInContextLabel(measuredAt: d8(14, 0)));

      expect(
        find.text('2:00 PM · Fasted · 19 h into your fast'),
        findsOneWidget,
      );
    });

    testWidgets('the fast rows tell the founder example and the footnote', (
      tester,
    ) async {
      final fast = (start: d7(19, 0), end: d8(15, 0));
      await tester.runAsync(() async {
        await meal(d7(18, 45));
        await meal(d8(18, 0));
        final sub = container.listen(foodFreeWindowProvider(fast), (_, _) {});
        addTearDown(sub.close);
        await container.read(foodFreeWindowProvider(fast).future);
      });
      await pumpUnder(tester, FoodFreeWindowRows(fast: fast));

      expect(find.text('Last meal before'), findsOneWidget);
      expect(find.text('7 Dec 6:45 PM'), findsOneWidget);
      expect(find.text('First meal after'), findsOneWidget);
      expect(find.text('8 Dec 6:00 PM'), findsOneWidget);
      expect(find.text('Without food'), findsOneWidget);
      expect(find.text('23 h 15 min'), findsOneWidget);
      expect(find.text('Eaten during the fast'), findsNothing);
      expect(
        find.text('Only meals with an eating time count.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'a meal in the fast adds its row; no meal before says at least',
      (tester) async {
        final fast = (start: d7(19, 0), end: d8(15, 0));
        await tester.runAsync(() async {
          await meal(d8(9, 0));
          final sub = container.listen(foodFreeWindowProvider(fast), (_, _) {});
          addTearDown(sub.close);
          await container.read(foodFreeWindowProvider(fast).future);
        });
        await pumpUnder(tester, FoodFreeWindowRows(fast: fast));

        expect(find.text('Eaten during the fast'), findsOneWidget);
        expect(find.text('1 meal'), findsOneWidget);
        expect(find.text('At least 14 h'), findsOneWidget);
      },
    );
  });

  test('the food-free text', () {
    expect(foodFreeText(const Duration(hours: 23, minutes: 15)), '23 h 15 min');
    expect(foodFreeText(const Duration(hours: 23)), '23 h');
    expect(foodFreeText(const Duration(minutes: 40)), '40 min');
    expect(
      foodFreeText(const Duration(hours: 23), atLeast: true),
      'At least 23 h',
    );
  });
}
