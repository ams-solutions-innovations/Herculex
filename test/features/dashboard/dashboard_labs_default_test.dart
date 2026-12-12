import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/dashboard/data/dashboard_config_repository.dart';
import 'package:herculex/features/dashboard/domain/dashboard_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Labs is never switched off: its tile is on the dashboard by default, near
/// the top, and Hercul Insights lives inside it instead of on the dashboard.
void main() {
  DashboardWidgetConfig labsSlot(DashboardConfig config) => config.widgets
      .firstWhere((w) => w.types.contains(DashboardWidgetType.labs));

  int labsIndex(DashboardConfig config) =>
      config.widgets.indexOf(labsSlot(config));

  Future<DashboardConfigRepository> repositoryWith(String? stored) async {
    SharedPreferences.setMockInitialValues({'dashboard_config_v1': ?stored});
    return DashboardConfigRepository(await SharedPreferences.getInstance());
  }

  test('a fresh install shows Labs near the top and no Hercul Insights', () {
    const defaults = DashboardConfig.defaults;

    expect(labsSlot(defaults).visible, isTrue);
    expect(labsIndex(defaults), 1);
    expect(
      DashboardWidgetType.values.map((t) => t.id),
      isNot(contains('hercul_insights')),
    );
  });

  test('a stored layout loses the Hercul Insights slot on load', () {
    final config = DashboardConfig.decode(
      'fasting_timer:1,hercul_insights:1,macros:1',
    );

    expect(config.encode(), isNot(contains('hercul_insights')));
    expect(config.widgets.first.type, DashboardWidgetType.fastingTimer);
  });

  test('Labs that nobody chose to hide is turned on once', () async {
    // What every existing phone holds: Labs appended hidden at the end.
    final repository = await repositoryWith(
      'fasting_timer:1,supplements:1,macros:1,labs:0',
    );

    final config = repository.load();

    expect(labsSlot(config).visible, isTrue);
    expect(labsIndex(config), 1);
  });

  test('hiding Labs afterwards is respected', () async {
    final repository = await repositoryWith('fasting_timer:1,macros:1,labs:0');
    final promoted = repository.load();

    await repository.save(promoted.toggleSlot(labsIndex(promoted), false));

    expect(labsSlot(repository.load()).visible, isFalse);
  });

  test('a fresh install that hides Labs keeps it hidden', () async {
    final repository = await repositoryWith(null);
    final first = repository.load();

    await repository.save(first.toggleSlot(labsIndex(first), false));

    expect(labsSlot(repository.load()).visible, isFalse);
  });

  test('Labs the user already turned on stays where they put it', () async {
    final repository = await repositoryWith('fasting_timer:1,macros:1,labs:1');

    expect(labsIndex(repository.load()), 2);
  });

  test('Labs stacked with other widgets is left alone', () async {
    final repository = await repositoryWith(
      'fasting_timer:1,macros:1,sleep+labs:0',
    );

    final config = repository.load();

    expect(labsSlot(config).visible, isFalse);
    expect(labsSlot(config).isStack, isTrue);
  });
}
