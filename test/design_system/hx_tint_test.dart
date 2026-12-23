import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

import '../support/card_harness.dart';

void main() {
  for (final b in Brightness.values) {
    final blocks = b == Brightness.dark ? HxBlocks.night : HxBlocks.day;

    testWidgets('a tint reaches down to plain glass, $b', (t) async {
      late Color? inside, outside;
      final ink = paletteOf(HxDesign.sage, b).onSurface;
      await pumpCard(
        t,
        Builder(
          builder: (context) {
            outside = HxTint.fillOf(context);
            return HxTint(
              block: HxBlock.training,
              child: GlassContainer(
                child: Builder(
                  builder: (context) {
                    inside = HxTint.fillOf(context);
                    return Column(
                      children: [
                        TextButton(onPressed: () {}, child: const Text('text')),
                        OutlinedButton(
                          onPressed: () {},
                          child: const Text('outline'),
                        ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        ),
        brightness: b,
      );
      expect(outside, isNull);
      expect(inside, blocks.training);
      final box = t.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(GlassContainer),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final d = box.decoration as BoxDecoration;
      expect(d.color, blocks.training);
      expect(d.boxShadow, anyOf(isNull, isEmpty));

      Color textColour(String label) =>
          DefaultTextStyle.of(t.element(find.text(label))).style.color!;
      expect(textColour('text'), ink);
      expect(textColour('outline'), ink);
      final outline = t.widget<Material>(
        find
            .descendant(
              of: find.byType(OutlinedButton),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(
        (outline.shape! as OutlinedBorder).side.color,
        ink.withValues(alpha: 0.12),
      );
    });

    testWidgets('standard passes no tint, $b', (t) async {
      late Color? inside;
      await pumpCard(
        t,
        HxTint(
          block: HxBlock.training,
          child: Builder(
            builder: (context) {
              inside = HxTint.fillOf(context);
              return const SizedBox.shrink();
            },
          ),
        ),
        design: HxDesign.standard,
        brightness: b,
      );
      expect(inside, isNull);
    });
  }
}
