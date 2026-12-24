import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/gamification/application/gamification_providers.dart';
import 'package:herculex/features/measurements/data/measurements_repository.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/application/tdee_providers.dart';
import 'package:herculex/features/physique/application/physique_providers.dart';
import 'package:herculex/features/profile/data/profile_layout_prefs.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/profile/presentation/profile_view.dart';
import 'package:herculex/features/profile/presentation/widgets/collapsible_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Measurements extends Fake implements MeasurementsRepository {
  @override
  Stream<List<BodyMeasurementData>> watchAll() => Stream.value(const []);

  @override
  Future<void> syncOnStartup() async {}
}

ProviderContainer _container(SharedPreferences prefs) {
  return ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      authSessionProvider.overrideWith((ref) => Stream.value(null)),
      syncStateProvider.overrideWith(
        (ref) => Stream.value(const SyncState(phase: SyncPhase.disabled)),
      ),
      measurementsRepositoryProvider.overrideWithValue(_Measurements()),
      activePhysiqueGoalProvider.overrideWith((ref) => Stream.value(null)),
      dreamPhysiqueSummaryProvider.overrideWith((ref) => Stream.value(null)),
      latestTdeeEstimateProvider.overrideWith((ref) => Stream.value(null)),
      levelProgressProvider.overrideWith((ref) => const Stream.empty()),
      funFactProvider.overrideWith((ref) async => null),
      effectiveTargetsProvider.overrideWith((ref, _) async => null),
    ],
  );
}

Future<ProviderContainer> _openProfile(
  WidgetTester tester,
  SharedPreferences prefs, {
  HxDesign design = HxDesign.standard,
}) async {
  tester.view.physicalSize = const Size(1080, 4800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final container = _container(prefs);
  await container
      .read(localProfileRepositoryProvider)
      .save(
        const Profile(
          goal: FitnessGoal.maintenance,
          activityLevel: ActivityLevel.lightlyActive,
          weightKg: 80,
        ),
      );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.buildTheme(
          Brightness.light,
          AppColorTheme.classicBlue,
          design,
        ),
        home: const ProfileView(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

/// Closing the container schedules drift's stream cleanup; let it run out.
Future<void> _leave(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(const SizedBox.shrink());
  container.dispose();
  await tester.pump(const Duration(seconds: 8));
}

void main() {
  group('ProfileLayoutPrefs', () {
    test('Body Stats starts open and Show more starts closed', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = ProfileLayoutPrefs(await SharedPreferences.getInstance());
      expect(prefs.bodyStatsOpen, isTrue);
      expect(prefs.bodyStatsShowMore, isFalse);
    });

    test('both states are written and read back', () async {
      SharedPreferences.setMockInitialValues({});
      final raw = await SharedPreferences.getInstance();
      final prefs = ProfileLayoutPrefs(raw);
      await prefs.setBodyStatsOpen(false);
      await prefs.setBodyStatsShowMore(true);
      final again = ProfileLayoutPrefs(raw);
      expect(again.bodyStatsOpen, isFalse);
      expect(again.bodyStatsShowMore, isTrue);
    });
  });

  group('CollapsibleSection', () {
    Widget host({
      required bool open,
      required ValueChanged<bool> onChanged,
      bool reduceMotion = false,
    }) {
      return MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: Scaffold(
            body: CollapsibleSection(
              title: 'Body Stats',
              open: open,
              onChanged: onChanged,
              child: const Text('inside'),
            ),
          ),
        ),
      );
    }

    testWidgets('shows its content only while open', (tester) async {
      await tester.pumpWidget(host(open: true, onChanged: (_) {}));
      expect(find.text('inside'), findsOneWidget);
      await tester.pumpWidget(host(open: false, onChanged: (_) {}));
      await tester.pumpAndSettle();
      expect(find.text('inside'), findsNothing);
    });

    testWidgets('tapping the heading asks for the opposite state', (
      tester,
    ) async {
      bool? asked;
      await tester.pumpWidget(host(open: true, onChanged: (v) => asked = v));
      await tester.tap(find.text('Body Stats'));
      expect(asked, isFalse);
    });

    testWidgets('exposes expanded state to assistive tech', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(open: true, onChanged: (_) {}));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Body Stats')),
        matchesSemantics(
          label: 'Body Stats',
          isButton: true,
          hasExpandedState: true,
          isExpanded: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('with Reduce Motion the content is gone in one frame', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(open: true, onChanged: (_) {}, reduceMotion: true),
      );
      await tester.pumpWidget(
        host(open: false, onChanged: (_) {}, reduceMotion: true),
      );
      await tester.pump();
      expect(find.text('inside'), findsNothing);
    });
  });

  group('Profile screen', () {
    testWidgets('in Sage, sex and activity level fold away with Body Stats', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'app_design': 'sage'});
      final prefs = await SharedPreferences.getInstance();
      final container = await _openProfile(
        tester,
        prefs,
        design: HxDesign.sage,
      );
      expect(find.text('Biological sex'), findsOneWidget);
      expect(find.text('Activity level'), findsOneWidget);

      await tester.tap(find.text('Body Stats'));
      await tester.pumpAndSettle();
      expect(find.text('Biological sex'), findsNothing);
      expect(find.text('Activity level'), findsNothing);
      await _leave(tester, container);
    });

    testWidgets('in Standard they stay outside Body Stats', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = await _openProfile(tester, prefs);

      await tester.tap(find.text('Body Stats'));
      await tester.pumpAndSettle();
      expect(find.text('Biological sex'), findsOneWidget);
      expect(find.text('Activity level'), findsOneWidget);
      await _leave(tester, container);
    });

    testWidgets('a closed Body Stats stays closed on the next visit', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var container = await _openProfile(tester, prefs);
      expect(find.text('Age'), findsWidgets);

      await tester.tap(find.text('Body Stats'));
      await tester.pumpAndSettle();
      expect(find.text('Age'), findsNothing);
      expect(prefs.getBool(ProfileLayoutPrefs.bodyStatsOpenKey), isFalse);

      await _leave(tester, container);
      container = await _openProfile(tester, prefs);
      expect(find.text('Age'), findsNothing);
      expect(find.text('Body Stats'), findsOneWidget);

      await tester.tap(find.text('Body Stats'));
      await tester.pumpAndSettle();
      expect(find.text('Age'), findsWidgets);
      await _leave(tester, container);
    });

    testWidgets('Show more is remembered too', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var container = await _openProfile(tester, prefs);
      expect(find.textContaining('Inseam'), findsNothing);

      await tester.tap(find.text('Show more'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Inseam'), findsOneWidget);
      expect(find.text('Show less'), findsOneWidget);

      await _leave(tester, container);
      container = await _openProfile(tester, prefs);
      expect(find.textContaining('Inseam'), findsOneWidget);
      expect(find.text('Show less'), findsOneWidget);
      await _leave(tester, container);
    });
  });
}
