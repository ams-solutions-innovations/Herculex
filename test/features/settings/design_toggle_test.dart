import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/settings/presentation/widgets/design_toggle.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _pump(
  WidgetTester t,
  Map<String, Object> prefsValues,
) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(c.dispose);
  await t.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(
        home: Scaffold(
          body: HxSettingsCard(
            children: [
              AppDesignTile(),
              HxSettingsDivider(),
              AppColorsOrStyleTile(),
            ],
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return c;
}

void main() {
  tearDown(() {
    AppColors.design = HxDesign.standard;
    AppColors.colorTheme = AppColorTheme.classicBlue;
  });

  testWidgets('picking Sage sets the design and hides App Colors', (t) async {
    final c = await _pump(t, {});
    expect(find.text('Design'), findsOneWidget);
    await t.tap(find.text('Standard'));
    await t.pumpAndSettle();
    expect(
      find.text('Calm paper cards, drawings, day and night'),
      findsOneWidget,
    );
    await t.tap(find.text('Simplified · Sage'));
    await t.pumpAndSettle();
    expect(c.read(appDesignProvider), HxDesign.sage);
    expect(find.text('App Colors'), findsNothing);
    expect(find.text('Style'), findsOneWidget);
    expect(find.text('Sage'), findsOneWidget);
  });

  testWidgets('Standard shows App Colors again with the old theme', (t) async {
    final c = await _pump(t, {
      'app_color_theme': 'pinky',
      'app_design': 'sage',
    });
    expect(find.text('App Colors'), findsNothing);
    await t.tap(find.text('Simplified · Sage'));
    await t.pumpAndSettle();
    await t.tap(find.text('Standard').last);
    await t.pumpAndSettle();
    expect(c.read(appDesignProvider), HxDesign.standard);
    expect(find.text('App Colors'), findsOneWidget);
    expect(find.text('Pinky'), findsOneWidget);
  });
}
