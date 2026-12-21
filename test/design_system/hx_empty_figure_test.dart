import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/components/hx_empty_figure.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

Future<void> pumpUnder(
  WidgetTester t,
  HxDesign d,
  Widget child, {
  double textScale = 1,
}) async {
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.buildTheme(
        Brightness.light,
        AppColorTheme.classicBlue,
        d,
      ),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(
          c,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: w!,
      ),
      home: Scaffold(body: Center(child: child)),
    ),
  );
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await t.pump();
}

void main() {
  testWidgets('standard renders the original icon and no doodle', (t) async {
    await pumpUnder(
      t,
      HxDesign.standard,
      const HxEmptyFigure(
        doodle: HxDoodleId.newPr,
        icon: Icons.emoji_events_outlined,
        iconColor: Color(0xFF123456),
      ),
    );
    final icon = t.widget<Icon>(find.byType(Icon));
    expect(icon.icon, Icons.emoji_events_outlined);
    expect(icon.size, 48);
    expect(icon.color, const Color(0xFF123456));
    expect(find.byType(HxDoodle), findsNothing);
  });

  testWidgets('sage renders the doodle and no icon', (t) async {
    await pumpUnder(
      t,
      HxDesign.sage,
      const HxEmptyFigure(
        doodle: HxDoodleId.newPr,
        icon: Icons.emoji_events_outlined,
      ),
    );
    expect(find.byType(HxDoodle), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('fits a narrow box at large text', (t) async {
    await pumpUnder(
      t,
      HxDesign.sage,
      const SizedBox(
        width: 280,
        child: Column(
          children: [
            HxEmptyFigure(
              doodle: HxDoodleId.meals,
              icon: Icons.restaurant_rounded,
            ),
            Text('No custom foods yet'),
            Text(
              'Tap the button below to create your first custom food.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      textScale: 2,
    );
    expect(t.takeException(), isNull);
  });
}
