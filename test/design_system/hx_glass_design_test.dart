import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_glass.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

Widget _app(HxDesign design, Widget child) => MaterialApp(
  theme: AppTheme.buildTheme(
    Brightness.light,
    AppColorTheme.classicBlue,
    design,
  ),
  home: Scaffold(body: Center(child: child)),
);

Color? _decoratedColor(WidgetTester t) {
  final box = t.widget<DecoratedBox>(
    find
        .descendant(
          of: find.byType(HxGlass),
          matching: find.byType(DecoratedBox),
        )
        .first,
  );
  return (box.decoration as BoxDecoration).color;
}

void main() {
  testWidgets('standard keeps the blur', (t) async {
    await t.pumpWidget(
      _app(HxDesign.standard, const HxGlass(child: Text('x'))),
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('sage draws a flat card', (t) async {
    await t.pumpWidget(_app(HxDesign.sage, const HxGlass(child: Text('x'))));
    expect(find.byType(BackdropFilter), findsNothing);
    expect(_decoratedColor(t), const Color(0xFFFFFFFF));
  });

  testWidgets('sage keeps an explicit fill', (t) async {
    await t.pumpWidget(
      _app(
        HxDesign.sage,
        const HxGlass(fill: Color(0xFF1F4D3A), child: Text('x')),
      ),
    );
    expect(_decoratedColor(t), const Color(0xFF1F4D3A));
  });

  testWidgets('sage lays a see-through fill onto the card', (t) async {
    await t.pumpWidget(
      _app(
        HxDesign.sage,
        const HxGlass(fill: Color(0x0F1C2B22), child: Text('x')),
      ),
    );
    final c = _decoratedColor(t)!;
    expect(c.a, 1.0);
    expect(
      c,
      Color.alphaBlend(const Color(0x0F1C2B22), const Color(0xFFFFFFFF)),
    );
  });
}
