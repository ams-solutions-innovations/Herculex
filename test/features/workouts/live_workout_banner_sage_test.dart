import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/presentation/widgets/live_workout_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    await db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            startedAt: DateTime.now().subtract(const Duration(minutes: 5)),
            name: const Value('Leg day'),
          ),
        );
  });

  tearDown(() => db.close());

  /// The banner runs a 1 s timer, so `pumpAndSettle` never returns.
  Future<void> pumpBanner(WidgetTester tester, HxDesign design) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(
          theme: AppTheme.buildTheme(
            Brightness.light,
            AppColorTheme.classicBlue,
            design,
          ),
          home: Scaffold(body: LiveWorkoutBanner(onResume: () {})),
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Cancels the ticker and drift's watch streams before the test ends.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Color titleColour(WidgetTester tester) =>
      tester.widget<Text>(find.textContaining('Leg day')).style!.color!;

  testWidgets('sage banner is flat with ink text', (tester) async {
    await pumpBanner(tester, HxDesign.sage);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(titleColour(tester), const Color(0xFF101A14));
    await unmount(tester);
  });

  testWidgets('standard banner is unchanged', (tester) async {
    await pumpBanner(tester, HxDesign.standard);
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(titleColour(tester), Colors.white);
    await unmount(tester);
  });
}
