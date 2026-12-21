import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/data/dashboard_config_repository.dart';
import 'package:herculex/features/dashboard/domain/dashboard_config.dart';
import 'package:herculex/features/dashboard/presentation/widgets/dashboard_customize_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> prefsWith(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues({
    // Already past the one-time step that turns a hidden Labs tile on.
    'dashboard_labs_promoted_v1': true,
    ...values,
  });
  return SharedPreferences.getInstance();
}

void main() {
  test('standard defaults are unchanged', () async {
    final repo = DashboardConfigRepository(await prefsWith({}));
    expect(repo.load().encode(), DashboardConfig.defaults.encode());
  });

  test('sage with nothing saved starts calm', () async {
    final repo = DashboardConfigRepository(await prefsWith({}));
    final calm = repo.load(calm: true);
    const hidden = {
      DashboardWidgetType.sleep,
      DashboardWidgetType.steps,
      DashboardWidgetType.remainingCalories,
      DashboardWidgetType.todaysPlan,
    };
    final defaults = DashboardConfig.defaults.widgets;
    expect(calm.widgets.map((w) => w.id), defaults.map((w) => w.id));
    for (var i = 0; i < defaults.length; i++) {
      final w = calm.widgets[i];
      final isHidden = !w.isStack && hidden.contains(w.type);
      expect(w.visible, isHidden ? isFalse : defaults[i].visible, reason: w.id);
    }
    expect(calm.encode(), DashboardConfig.calmDefaults.encode());
  });

  test(
    'sage treats empty or unreadable saved text like nothing saved',
    () async {
      for (final raw in ['', '   ', 'nonsense-id:1']) {
        final repo = DashboardConfigRepository(
          await prefsWith({'dashboard_config_v1': raw}),
        );
        expect(
          repo.load(calm: true).encode(),
          DashboardConfig.calmDefaults.encode(),
          reason: '"$raw"',
        );
        expect(
          repo.load().encode(),
          DashboardConfig.defaults.encode(),
          reason: '"$raw"',
        );
      }
    },
  );

  test('a saved layout wins', () async {
    final saved = DashboardConfig([
      const DashboardWidgetConfig([DashboardWidgetType.sleep]),
      const DashboardWidgetConfig([DashboardWidgetType.macros]),
    ]);
    final repo = DashboardConfigRepository(
      await prefsWith({'dashboard_config_v1': saved.encode()}),
    );
    final loaded = repo.load(calm: true);
    expect(loaded.encode(), DashboardConfig.decode(saved.encode()).encode());
    expect(loaded.widgets.first.type, DashboardWidgetType.sleep);
    expect(loaded.widgets.first.visible, isTrue);
  });

  for (final (design, title) in [
    (HxDesign.standard, 'Customize Dashboard'),
    (HxDesign.sage, 'Adjust cards'),
  ]) {
    testWidgets('the sheet title follows the look: $title', (t) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 1.0;
      addTearDown(() {
        t.view.resetPhysicalSize();
        t.view.resetDevicePixelRatio();
      });
      final prefs = await prefsWith({});
      await t.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: AppTheme.buildTheme(
              Brightness.light,
              AppColorTheme.classicBlue,
              design,
            ),
            home: const Scaffold(body: DashboardCustomizeSheet()),
          ),
        ),
      );
      await t.pump();
      expect(find.text(title), findsOneWidget);
      expect(
        find.text(
          title == 'Adjust cards' ? 'Customize Dashboard' : 'Adjust cards',
        ),
        findsNothing,
      );
    });
  }

  test('the notifier follows the design when nothing is saved', () async {
    final prefs = await prefsWith({});
    final c = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(c.dispose);
    // `AppColors.design` is global; put it back for the next test.
    addTearDown(() => AppColors.design = HxDesign.standard);
    expect(
      c.read(dashboardConfigProvider).encode(),
      DashboardConfig.defaults.encode(),
    );
    c.read(appDesignProvider.notifier).set(HxDesign.sage);
    expect(
      c.read(dashboardConfigProvider).encode(),
      DashboardConfig.calmDefaults.encode(),
    );
  });
}
