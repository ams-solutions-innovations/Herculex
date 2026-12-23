import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/sleep_tag.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_patterns_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';
import 'intelligence/fixtures.dart';

PersonalPattern _pattern({
  String? first = '2026-10-01',
  String? last = '2026-12-01',
  bool stretch = true,
  PatternStrength strength = PatternStrength.consistent,
}) => PersonalPattern(
  exposure: DayExposure.alcohol,
  outcome: PatternOutcome.sleepingHr,
  nWith: 8,
  nWithout: 40,
  medianWith: 58,
  medianWithout: 52,
  delta: 6,
  effectMads: 2.1,
  consistency: 0.75,
  nOnEffectSide: 6,
  pValue: 0.01,
  strength: strength,
  firstNightIso: first,
  lastNightIso: last,
  solidStretch: stretch,
);

void main() {
  test('a pattern carries the first and last night it compared', () {
    final base = syntheticNights(count: 90, endIso: '2026-12-08');
    final alcohol = {for (var k = 0; k < 12; k++) 3 + k * 7};
    final nights = [
      for (var i = 0; i < base.length; i++)
        alcohol.contains(i) ? adjust(base[i], hrDelta: 6) : base[i],
    ];
    final found = findPersonalPatterns(
      nights: nights,
      exposuresByNight: {
        for (var i = 0; i < nights.length; i++)
          nights[i].dateIso: {if (alcohol.contains(i)) DayExposure.alcohol},
      },
      asOfIso: '2026-12-08',
    ).firstWhere((p) => p.outcome == PatternOutcome.sleepingHr);

    final dates = [for (final n in nights) n.dateIso]..sort();
    expect(found.firstNightIso, dates.first);
    expect(found.lastNightIso, dates.last);
    // Once a week for twelve weeks.
    expect(found.solidStretch, isTrue);
  });

  test('one old night and three weeks of them is no stretch', () {
    final base = syntheticNights(count: 90, endIso: '2026-12-08');
    // Night 3, then every other night of the last three weeks.
    final alcohol = {3, for (var k = 70; k < 90; k += 2) k};
    final nights = [
      for (var i = 0; i < base.length; i++)
        alcohol.contains(i) ? adjust(base[i], hrDelta: 6) : base[i],
    ];
    final found = findPersonalPatterns(
      nights: nights,
      exposuresByNight: {
        for (var i = 0; i < nights.length; i++)
          nights[i].dateIso: {if (alcohol.contains(i)) DayExposure.alcohol},
      },
      asOfIso: '2026-12-08',
    ).firstWhere((p) => p.outcome == PatternOutcome.sleepingHr);

    expect(found.solidStretch, isFalse);
  });

  group('how sure a pattern is', () {
    test('without dates it is not shown', () {
      expect(
        patternConfidence(_pattern(first: null, last: null)),
        Confidence.hidden,
      );
    });

    test('it follows the two and six week floors', () {
      expect(
        patternConfidence(_pattern(first: '2026-11-19', last: '2026-12-01')),
        Confidence.hidden,
      );
      expect(
        patternConfidence(_pattern(first: '2026-11-01', last: '2026-12-01')),
        Confidence.early,
      );
      expect(patternConfidence(_pattern()), Confidence.solid);
    });

    test('an emerging pattern stays early after ten weeks', () {
      expect(
        patternConfidence(
          _pattern(first: '2026-09-22', strength: PatternStrength.emerging),
        ),
        Confidence.early,
      );
    });

    test('one old night and a recent burst is not solid', () {
      expect(patternConfidence(_pattern(stretch: false)), Confidence.early);
    });
  });

  group('the provider', () {
    late AppDatabase db;
    late ProviderContainer container;

    setUp(() async {
      db = await openTestDatabase();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 9, 12))),
        ],
      );
    });
    tearDown(() async {
      container.dispose();
      await db.close();
    });

    // Twelve nights, every third after alcohol and two hours shorter.
    Future<void> seedTwelve() async {
      final tags = container.read(sleepTagsRepositoryProvider);
      for (var back = 0; back < 12; back++) {
        final day = DateTime(2026, 12, 9 - back);
        final iso = day.toIso8601String().substring(0, 10);
        final drank = back % 3 == 0;
        await db
            .into(db.healthSamples)
            .insert(
              HealthSamplesCompanion.insert(
                dateIso: iso,
                kind: 'sleep_hours',
                value: (drank ? 6.0 : 8.0) + (back % 5) * 0.05,
              ),
            );
        if (drank) await tags.setTags(iso, {SleepTag.alcohol});
      }
    }

    test('sage holds back a pattern from under two weeks', () async {
      await seedTwelve();
      final sub = container.listen(personalPatternsProvider, (_, _) {});
      addTearDown(sub.close);

      final standard = await container.read(personalPatternsProvider.future);
      expect(standard, isNotEmpty);

      container.read(appDesignProvider.notifier).set(HxDesign.sage);
      expect(await container.read(personalPatternsProvider.future), isEmpty);
    });
  });

  for (final design in HxDesign.values) {
    testWidgets('the badge says how sure, ${design.name}', (t) async {
      await t.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.buildTheme(
              Brightness.light,
              AppColorTheme.classicBlue,
              design,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: SleepPatternsCard(
                  patterns: [
                    _pattern(),
                    _pattern(first: '2026-11-01'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      final sage = design == HxDesign.sage;
      expect(find.text(sage ? 'Solid' : 'Clear pattern'), findsWidgets);
      expect(
        find.text(sage ? 'Early pattern' : 'Early sign'),
        sage ? findsOneWidget : findsNothing,
      );
      expect(find.text(sage ? 'Clear pattern' : 'Solid'), findsNothing);
    });
  }
}
