// The check-in's motion: one face bends into the rating that is picked, each
// pick and the save give a haptic, and after saving the felt and measured bars
// grow together. Reduce Motion shows every end state at once.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/components/hx_reveal.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_check_in_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_mood_face.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';

const _night = '2026-12-14';

final _record = SleepRecord(dateIso: _night, totalHours: 7.2);

const _goodNight = SleepRecoveryScore(
  score: 82,
  category: SleepRecoveryCategory.prime,
  title: 'Good night',
  description: 'A solid night. Train as planned.',
);

/// The mouth curve the face last painted.
double _curve(WidgetTester tester, {int? size}) => tester
    .widgetList<CustomPaint>(
      find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is SleepMoodFace && (size == null || w.size == size),
        ),
        matching: find.byType(CustomPaint),
      ),
    )
    .map((c) => c.painter)
    .whereType<SleepMoodFacePainter>()
    .single
    .curve;

Widget _face(SleepMood mood, {bool reduceMotion = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduceMotion),
  child: MaterialApp(
    theme: AppTheme.darkTheme,
    home: Scaffold(
      body: Center(child: SleepMoodFace(mood: mood)),
    ),
  ),
);

void main() {
  group('the face', () {
    testWidgets('is a soft tint with eyes in its own colour in every '
        'Simplified design, and solid in Standard', (tester) async {
      for (final design in HxDesign.values) {
        for (final brightness in Brightness.values) {
          final hx = HxColors.of(brightness, AppColorTheme.classicBlue, design);
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.buildTheme(
                brightness,
                AppColorTheme.classicBlue,
                design,
              ),
              themeAnimationDuration: Duration.zero,
              home: const Scaffold(
                body: Center(child: SleepMoodFace(mood: SleepMood.poor)),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final face = tester
              .widgetList<CustomPaint>(find.byType(CustomPaint))
              .map((c) => c.painter)
              .whereType<SleepMoodFacePainter>()
              .single;
          final reason = '${design.name} ${brightness.name}';
          if (design.isSimplified) {
            expect(face.feature, hx.warning, reason: reason);
            expect(face.face.a, lessThan(0.3), reason: reason);
          } else {
            expect(face.feature, hx.background, reason: reason);
            expect(face.face, hx.warning, reason: reason);
          }
        }
      }
    });

    testWidgets('bends from one rating to the next', (tester) async {
      await tester.pumpWidget(_face(SleepMood.awful));
      expect(_curve(tester), SleepMoodFace.curveFor(SleepMood.awful));

      await tester.pumpWidget(_face(SleepMood.great));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_curve(tester), greaterThan(-1));
      expect(_curve(tester), lessThan(1));

      await tester.pumpAndSettle();
      expect(_curve(tester), SleepMoodFace.curveFor(SleepMood.great));
    });

    testWidgets('with Reduce Motion it changes at once', (tester) async {
      await tester.pumpWidget(_face(SleepMood.awful, reduceMotion: true));
      await tester.pumpWidget(_face(SleepMood.great, reduceMotion: true));
      await tester.pump();
      expect(_curve(tester), SleepMoodFace.curveFor(SleepMood.great));
    });
  });

  group('the sheet', () {
    late SharedPreferences prefs;
    final haptics = <String>[];

    Future<void> openSheet(
      WidgetTester tester, {
      bool reduceMotion = false,
    }) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      if (reduceMotion) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(reduceMotion: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
      }
      haptics.clear();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(
              '${call.arguments}'.replaceAll('HapticFeedbackType.', ''),
            );
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 14, 9))),
          sleepRecordForNightProvider(
            _night,
          ).overrideWith((ref) => Stream.value(_record)),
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
      await tester.tap(find.text('How did you sleep?'));
      await tester.pumpAndSettle();
    }

    Future<void> tapText(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(text).last);
    }

    /// How far along the felt-and-measured bars are, 0 to 1.
    List<double> grown(WidgetTester tester) => [
      for (final t in tester.widgetList<Transform>(
        find.descendant(
          of: find.byType(HxGrow),
          matching: find.byType(Transform),
        ),
      ))
        t.transform.entry(0, 0),
    ];

    testWidgets('the big face follows the pick, and each stop gives a haptic', (
      tester,
    ) async {
      await openSheet(tester);
      expect(_curve(tester, size: 72), SleepMoodFace.curveFor(SleepMood.okay));

      await tapText(tester, 'Poor');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_curve(tester, size: 72), lessThan(0));
      await tester.pumpAndSettle();
      expect(_curve(tester, size: 72), SleepMoodFace.curveFor(SleepMood.poor));
      expect(haptics, ['selectionClick']);

      // The same face again is not a new stop.
      await tapText(tester, 'Poor');
      await tester.pumpAndSettle();
      expect(haptics, ['selectionClick']);
    });

    testWidgets('saving gives a haptic and the bars grow together', (
      tester,
    ) async {
      await openSheet(tester);
      await tapText(tester, 'Great');
      await tester.pumpAndSettle();
      await tapText(tester, 'Save');
      // The save is awaited, then the result is built and its clock starts.
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(haptics, ['selectionClick', 'mediumImpact']);
      final partway = grown(tester);
      expect(partway, hasLength(2));
      expect(partway[0], closeTo(partway[1], 1e-9));
      expect(partway[0], inExclusiveRange(0, 1));

      await tester.pumpAndSettle();
      expect(grown(tester), [1, 1]);
    });

    testWidgets('with Reduce Motion the bars are full on the first frame', (
      tester,
    ) async {
      await openSheet(tester, reduceMotion: true);
      await tapText(tester, 'Great');
      await tester.pumpAndSettle();
      await tapText(tester, 'Save');
      await tester.pump();
      await tester.pump();

      expect(grown(tester), [1, 1]);
    });
  });
}
