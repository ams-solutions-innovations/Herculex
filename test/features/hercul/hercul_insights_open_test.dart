import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/hercul/application/hercul_providers.dart';
import 'package:herculex/features/hercul/domain/hercul_assessment.dart';
import 'package:herculex/features/hercul/domain/hercul_context.dart';
import 'package:herculex/features/hercul/domain/hercul_rule.dart';
import 'package:herculex/features/hercul/presentation/views/hercul_insights_report_view.dart';
import 'package:herculex/features/labs/application/labs_providers.dart';
import 'package:herculex/features/labs/domain/labs_models.dart';

const _first =
    'Four hours of sleep and your lifts dipped. Sleep debt taxes bar speed '
    'first. Get to bed on time tonight instead of grinding sloppy reps.';
const _second = 'Train smart at RPE 7 and go to bed early.';

Future<void> _open(
  WidgetTester tester,
  HxDesign design, {
  HerculCta? cta,
}) async {
  tester.view.physicalSize = const Size(390, 6000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final herculContext = HerculContext(
    scalars: const {},
    now: DateTime(2026, 12, 14, 9),
  );
  final report = HerculInsightsReport.build(
    context: herculContext,
    messages: [
      HerculMessage(
        ruleId: 'r1',
        domain: HerculDomain.recovery,
        priority: 1,
        text: _first,
        cta: cta,
      ),
      const HerculMessage(
        ruleId: 'r2',
        domain: HerculDomain.recovery,
        priority: 1,
        text: _second,
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        labsConsentProvider.overrideWithValue(const LabsConsent()),
        profileProvider.overrideWith((ref) => Stream.value(null)),
        herculInsightsReportProvider.overrideWith((ref) async => report),
        herculRulesProvider.overrideWith((ref) async => const <HerculRule>[]),
        herculContextProvider.overrideWith((ref) async => herculContext),
      ],
      child: MaterialApp(
        theme: AppTheme.buildTheme(
          Brightness.light,
          AppColorTheme.classicBlue,
          design,
        ),
        home: const HerculInsightsReportView(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'in Sage everything is open and the headline is said once, whole',
    (tester) async {
      await _open(tester, HxDesign.sage);

      expect(find.byType(ExpansionTile), findsNothing);
      expect(find.text('Weight'), findsOneWidget);
      expect(find.text('Drivers'), findsOneWidget);
      expect(find.text(_first), findsOneWidget);
      expect(tester.widget<Text>(find.text(_first)).maxLines, isNull);
      expect(find.text(_second), findsOneWidget);
    },
  );

  testWidgets('a headline that leads somewhere shows it', (tester) async {
    await _open(tester, HxDesign.sage);
    expect(find.byKey(const ValueKey('hercul-headline-go')), findsNothing);

    await _open(
      tester,
      HxDesign.sage,
      cta: const HerculCta(type: 'route', value: '/sleep'),
    );
    expect(find.byKey(const ValueKey('hercul-headline-go')), findsOneWidget);
  });

  testWidgets('Standard keeps Details folded', (tester) async {
    await _open(tester, HxDesign.standard);

    expect(find.byType(ExpansionTile), findsOneWidget);
    expect(find.text('Drivers'), findsNothing);
    expect(find.text(_first), findsNWidgets(2));
  });
}
