import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_card.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

import '../support/card_harness.dart';

const _accent = Color(0xFFB3261E);

/// The decoration of the box the card paints itself with.
Future<BoxDecoration> _cardDecoration(
  WidgetTester t,
  HxDesign design,
  Widget card,
) async {
  await pumpCard(t, card, design: design);
  final box = t.widget<DecoratedBox>(
    find
        .descendant(
          of: find.byKey(const ValueKey('card')),
          matching: find.byType(DecoratedBox),
        )
        .first,
  );
  return box.decoration as BoxDecoration;
}

void main() {
  const card = HxCard(
    key: ValueKey('card'),
    accent: _accent,
    child: SizedBox(height: 40),
  );

  testWidgets('an accent card is one solid colour in Sage, with no tinted '
      'outline', (t) async {
    final d = await _cardDecoration(t, HxDesign.sage, card);
    final paper = paletteOf(
      HxDesign.sage,
      Brightness.light,
    ).surfaceContainerLowest;

    expect(d.gradient, isNull);
    expect(d.color, Color.alphaBlend(_accent.withValues(alpha: 0.12), paper));
    expect(
      (d.border! as Border).top.color.toARGB32() & 0x00FFFFFF,
      isNot(_accent.toARGB32() & 0x00FFFFFF),
    );
  });

  testWidgets('an accent card keeps its sheen and outline in Standard', (
    t,
  ) async {
    final d = await _cardDecoration(t, HxDesign.standard, card);

    expect(d.gradient, isA<LinearGradient>());
    expect((d.border! as Border).top.color, _accent.withValues(alpha: 0.3));
  });

  final sheen = BoxDecoration(
    gradient: LinearGradient(
      colors: [_accent.withValues(alpha: 0.35), Colors.white],
    ),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: _accent),
  );

  Widget boxed({bool keepBorder = false}) => Builder(
    key: const ValueKey('card'),
    builder: (context) => DecoratedBox(
      decoration: context.hxFlat(sheen, keepBorder: keepBorder),
      child: const SizedBox(height: 40),
    ),
  );

  testWidgets('hxFlat leaves Standard alone', (t) async {
    expect(await _cardDecoration(t, HxDesign.standard, boxed()), sheen);
  });

  testWidgets('hxFlat paints a strong sheen as a light solid tint in Sage', (
    t,
  ) async {
    final d = await _cardDecoration(t, HxDesign.sage, boxed());
    final paper = paletteOf(
      HxDesign.sage,
      Brightness.light,
    ).surfaceContainerLowest;

    expect(d.gradient, isNull);
    expect(d.color, Color.alphaBlend(_accent.withValues(alpha: 0.14), paper));
    expect(d.border, isNull);
    expect(d.borderRadius, BorderRadius.circular(20));
  });

  testWidgets('hxFlat keeps an outline that marks a selection', (t) async {
    final d = await _cardDecoration(t, HxDesign.sage, boxed(keepBorder: true));

    expect(d.border, sheen.border);
  });
}
