import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/features/settings/application/night_mode_providers.dart';
import 'package:herculex/features/settings/presentation/widgets/day_night_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _pump(
  WidgetTester t,
  Map<String, Object> prefsValues,
) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      // Unknown, so the sunset is the fixed 19:00 wherever the test runs.
      deviceZoneProvider.overrideWith((ref) async => 'Mars/Olympus'),
    ],
  );
  addTearDown(c.dispose);
  await t.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(
        home: Scaffold(body: HxSettingsCard(children: [ThemeTile()])),
      ),
    ),
  );
  await t.pumpAndSettle();
  return c;
}

Future<void> _choose(WidgetTester t, String label) async {
  await t.tap(find.byType(DropdownButton<DayNight>));
  await t.pumpAndSettle();
  await t.tap(find.text(label).last);
  await t.pumpAndSettle();
}

void main() {
  const sage = {'app_design': 'sage', 'theme_mode': 'light'};

  testWidgets('Sage asks for day and night: Light, Dark or Auto', (t) async {
    await _pump(t, sage);
    expect(find.text('Day & night'), findsOneWidget);
    expect(find.text('Theme'), findsNothing);
    expect(find.textContaining('Night starts'), findsNothing);
    final picker = t.widget<DropdownButton<DayNight>>(
      find.byType(DropdownButton<DayNight>),
    );
    expect(
      [for (final item in picker.items!) item.value],
      [DayNight.light, DayNight.dark, DayNight.auto],
    );
  });

  testWidgets('Auto says when night starts today', (t) async {
    final c = await _pump(t, sage);
    await _choose(t, 'Auto');
    expect(c.read(autoNightProvider), isTrue);
    expect(
      find.text(
        'Night starts at sunset (7:00 PM today) or when you start winding '
        'down, whichever comes first.',
      ),
      findsOneWidget,
    );
    // The saved mode stays for Standard and for turning Auto off.
    expect(c.read(themeModeProvider), ThemeMode.light);
  });

  testWidgets('choosing Light turns Auto off', (t) async {
    final c = await _pump(t, {...sage, NightPrefs.auto: true});
    await _choose(t, 'Light');
    expect(c.read(autoNightProvider), isFalse);
    expect(c.read(themeModeProvider), ThemeMode.light);
    expect(find.textContaining('Night starts'), findsNothing);
  });

  testWidgets('a saved System stays, as a fourth choice', (t) async {
    final c = await _pump(t, {'app_design': 'sage', 'theme_mode': 'system'});
    expect(find.text('System'), findsOneWidget);
    final picker = t.widget<DropdownButton<DayNight>>(
      find.byType(DropdownButton<DayNight>),
    );
    expect(picker.items!.length, 4);
    expect(c.read(themeModeProvider), ThemeMode.system);
  });

  testWidgets('Standard keeps its Theme row', (t) async {
    await _pump(t, {'theme_mode': 'light', NightPrefs.auto: true});
    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('Day & night'), findsNothing);
    expect(find.text('Auto'), findsNothing);
  });
}
