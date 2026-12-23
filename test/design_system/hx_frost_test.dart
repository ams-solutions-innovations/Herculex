import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

void main() {
  Future<Color> pumpFrost(WidgetTester tester, HxDesign design) async {
    late Color fill;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildTheme(
          Brightness.light,
          AppColorTheme.classicBlue,
          design,
        ),
        home: HxFrost(
          sigma: 20,
          child: Builder(
            builder: (context) {
              fill = HxFrost.fill(context, Colors.white, alpha: 0.9);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    return fill;
  }

  testWidgets('standard blurs and keeps the translucent fill', (tester) async {
    final fill = await pumpFrost(tester, HxDesign.standard);
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(fill.a, closeTo(0.9, 0.001));
  });

  testWidgets('sage does not blur and fills opaque', (tester) async {
    final fill = await pumpFrost(tester, HxDesign.sage);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(fill.a, 1.0);
  });
}
