import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/hercul/application/hercul_providers.dart';
import 'package:herculex/features/hercul/domain/hercul_assessment.dart';
import 'package:herculex/features/hercul/domain/hercul_context.dart';
import 'package:herculex/features/labs/application/labs_providers.dart';
import 'package:herculex/features/labs/domain/labs_models.dart';
import 'package:herculex/features/labs/presentation/labs_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _trainingNote =
    "Training isn't expected every day, so coverage isn't a score.";
const _sleepNote = "Nights with no sleep recorded aren't counted.";

final _snapshot = LabsSnapshot(
  period: LabsPeriod(DateTime(2026, 10), DateTime(2026, 11)),
  generatedAt: DateTime(2026, 10, 30),
  findings: const [],
);

LabsFinding _change({
  LabsCategory category = LabsCategory.sleep,
  List<String> limitations = const ['Only counts days you logged.'],
}) => LabsFinding(
  id: 'trend:test',
  category: category,
  title: 'Sleep duration',
  detail: 'Recorded average: 7.4 → 7.0 h.',
  support: 'Descriptive change',
  points: const [],
  coverage: .5,
  before: 7.4,
  after: 7,
  delta: -.4,
  unit: 'h',
  limitations: limitations,
);

LabsFinding _link({
  String support = 'Exploratory association',
  double low = .21,
  double high = .68,
  double r = .45,
  List<LabsObservation> points = const [],
}) => LabsFinding(
  id: 'association:test',
  category: LabsCategory.sleep,
  title: 'Sleep & comparable strength',
  detail: 'Time-adjusted weekly association r=0.45; 12 weekly blocks.',
  support: support,
  points: points,
  coverage: .5,
  p: .01,
  q: .03,
  r: r,
  intervalLow: low,
  intervalHigh: high,
  method: 'weekly-detrended-block-permutation-bh-v1',
);

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(430, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        labsConsentProvider.overrideWithValue(
          LabsConsent(
            enabled: true,
            history: true,
            categories: LabsCategory.values.toSet(),
            since: DateTime(2026),
          ),
        ),
        labsSnapshotProvider(30).overrideWith(
          (ref) async => LabsSnapshot(
            period: _snapshot.period,
            generatedAt: _snapshot.generatedAt,
            findings: [_link()],
          ),
        ),
        herculInsightsReportProvider.overrideWith(
          (ref) async => HerculInsightsReport.build(
            context: HerculContext(now: DateTime(2026, 10, 16)),
            messages: const [],
          ),
        ),
      ],
      child: MaterialApp(theme: AppTheme.darkTheme, home: home),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, LabsFinding f) =>
    _pump(tester, LabsFindingView(finding: f, snapshot: _snapshot));

/// Every visible string, so a number or a term cannot hide in any widget.
String _screenText(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(find.byType(Text))) t.data ?? '',
].join('\n');

Future<void> _expandMethod(WidgetTester tester) async {
  await tester.tap(find.text('How we worked this out'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a sleep card says nothing about training', (tester) async {
    await _open(tester, _change());
    expect(find.text(_trainingNote), findsNothing);
    expect(find.text(_sleepNote), findsOneWidget);
  });

  testWidgets('a training card keeps the training note', (tester) async {
    await _open(tester, _change(category: LabsCategory.training));
    expect(find.text(_trainingNote), findsOneWidget);
    expect(find.text(_sleepNote), findsNothing);
  });

  testWidgets('other categories get no coverage note', (tester) async {
    await _open(tester, _change(category: LabsCategory.nutrition));
    expect(find.text(_trainingNote), findsNothing);
    expect(find.text(_sleepNote), findsNothing);
  });

  testWidgets('the change keeps its unit and says what it compares', (
    tester,
  ) async {
    await _open(tester, _change());
    expect(find.text('vs first half'), findsOneWidget);
    expect(find.text('h'), findsNothing);
    expect(find.text('−0.4 h'), findsNWidgets(2));
  });

  testWidgets('support levels are named in plain words', (tester) async {
    await _open(tester, _change());
    expect(find.text('Change you logged'), findsOneWidget);
    expect(_screenText(tester), isNot(contains('Descriptive')));
  });

  testWidgets('a link shows no q, interval or r', (tester) async {
    await _open(tester, _link());
    expect(find.text('They move together'), findsOneWidget);
    expect(find.textContaining('Early sign'), findsWidgets);
    final text = _screenText(tester);
    expect(text, isNot(contains('q =')));
    expect(text.toLowerCase(), isNot(contains('interval')));
    expect(text, isNot(contains('0.21')));
    expect(text, isNot(contains('r=')));
    expect(text, isNot(contains('ADJUSTED Q')));
  });

  testWidgets('the method stays folded until asked for', (tester) async {
    await _open(tester, _link());
    expect(find.textContaining('compared week by week'), findsNothing);
    await _expandMethod(tester);
    expect(find.textContaining('compared week by week'), findsOneWidget);
    expect(find.textContaining('0.45'), findsOneWidget);
  });

  testWidgets('even the opened method uses no statistics terms', (
    tester,
  ) async {
    await _open(tester, _link());
    await _expandMethod(tester);
    final text = _screenText(tester).toLowerCase();
    for (final term in [
      'q =',
      'r=',
      'association',
      'bootstrap',
      'serial dependence',
      'multiple-comparison',
      'detrended',
      'causation',
    ]) {
      expect(text, isNot(contains(term)), reason: term);
    }
  });

  testWidgets('limitations sit with the method', (tester) async {
    await _open(tester, _change());
    expect(find.textContaining('Only counts days'), findsNothing);
    await _expandMethod(tester);
    expect(find.textContaining('Only counts days'), findsOneWidget);
  });

  testWidgets('a link that goes the other way says so', (tester) async {
    await _open(tester, _link(low: -.7, high: -.2));
    expect(find.text('They move opposite ways'), findsOneWidget);
  });

  testWidgets('no link is an answer, not a failure to work one out', (
    tester,
  ) async {
    await _open(
      tester,
      _link(support: 'Inconclusive', low: -.4, high: .3, r: -.04),
    );
    expect(find.text('No link so far'), findsWidgets);
    expect(find.textContaining('stayed about the same'), findsOneWidget);
    expect(find.textContaining('Early sign'), findsNothing);
  });

  testWidgets('a link that may be chance says it is too early', (tester) async {
    await _open(
      tester,
      _link(support: 'Inconclusive', low: -.2, high: .8, r: .4),
    );
    expect(find.text('Too early to say'), findsOneWidget);
    expect(find.textContaining('moved together a little'), findsOneWidget);
  });

  testWidgets('sets per minute says how it is counted', (tester) async {
    LabsObservation at(int day) => LabsObservation(
      id: 'o$day',
      category: LabsCategory.training,
      metric: 'density',
      at: DateTime(2026, 10, day),
      value: .3,
      unit: 'sets/min',
      source: 'workout',
    );
    await _open(tester, _link(points: [at(2), at(9)]));
    expect(find.textContaining('from Start to Finish'), findsOneWidget);
    expect(find.textContaining('Each dot is one day'), findsOneWidget);
  });

  testWidgets('the overview card shows no q or interval', (tester) async {
    await _pump(tester, const LabsView());
    expect(find.text('They move together'), findsOneWidget);
    expect(find.text('Early sign'), findsOneWidget);
    final text = _screenText(tester);
    expect(text, isNot(contains('q =')));
    expect(text, isNot(contains('0.21')));
    expect(text, isNot(contains('Exploratory')));
  });
}
