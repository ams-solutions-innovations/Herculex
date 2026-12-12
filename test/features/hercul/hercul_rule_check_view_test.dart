import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/hercul/application/hercul_providers.dart';
import 'package:herculex/features/hercul/domain/hercul_context.dart';
import 'package:herculex/features/hercul/domain/hercul_rule.dart';
import 'package:herculex/features/hercul/presentation/views/hercul_rule_check_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const rule = HerculRule(
    id: 'protein-low',
    domain: HerculDomain.nutrition,
    priority: 50,
    cooldownDays: 3,
    requires: [],
    when: [
      HerculCondition(
        signal: HerculSignals.proteinPct7d,
        op: ConditionOp.lt,
        value: 0.8,
      ),
    ],
    copy: {
      HerculTone.normal: 'Protein at {nutrition.proteinPct7d|pct}%.',
      HerculTone.honest: 'Protein is at {nutrition.proteinPct7d|pct}%.',
    },
  );

  Future<SharedPreferences> pumpView(WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          profileProvider.overrideWith((ref) => Stream.value(null)),
          herculRulesProvider.overrideWith((ref) async => const [rule]),
          herculMessageLogProvider.overrideWith((ref) async => const {}),
          herculContextProvider.overrideWith(
            (ref) async => HerculContext(
              now: DateTime(2026, 12, 10, 9),
              scalars: const {HerculSignals.proteinPct7d: 0.6},
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const HerculRuleCheckView(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return prefs;
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('each rule shows what it saw and what it would say', (
    tester,
  ) async {
    await pumpView(tester);

    expect(find.text('protein-low'), findsOneWidget);
    expect(find.text('nutrition.proteinPct7d < 0.8 → 0.6'), findsOneWidget);
    expect(find.text('Protein at 60%.'), findsOneWidget);
    expect(find.text('matched'), findsOneWidget);
  });

  testWidgets('a mark is kept when the screen is opened again', (tester) async {
    await pumpView(tester);
    await tester.tap(find.text('Kill'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await pumpView(tester);

    final button =
        tester.widget(find.byWidgetPredicate((w) => w is SegmentedButton))
            as SegmentedButton;
    expect(button.selected.map((m) => '$m'), ['RuleMark.kill']);
  });

  testWidgets('Copy all puts the marked dump on the clipboard', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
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
    await pumpView(tester);
    await tester.tap(find.text('Keep'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Copy all'));
    await tester.pumpAndSettle();

    expect(copied, contains('protein-low [KEEP] matched'));
  });
}
