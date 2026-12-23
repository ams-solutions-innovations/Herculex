import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/presentation/widgets/dashboard_shared.dart';

import '../../support/card_harness.dart';

const _accent = Color(0xFF123456);

BoxDecoration _surface(WidgetTester t, Finder scope) =>
    t
            .widget<DecoratedBox>(
              find
                  .descendant(of: scope, matching: find.byType(DecoratedBox))
                  .first,
            )
            .decoration
        as BoxDecoration;

Widget _card({HxBlock? block}) =>
    dashboardCard(accent: _accent, block: block, child: const Text('x'));

Widget _pill({HxBlock? block}) =>
    DashboardPill(color: _accent, block: block, child: const Text('x'));

Widget _tile({Color? fill}) => SizedBox(
  height: 120,
  child: HxStatTile(
    label: 'FAT',
    value: '40g',
    icon: Icons.water_drop,
    accent: _accent,
    fill: fill,
    progress: 0.5,
  ),
);

void main() {
  for (final b in Brightness.values) {
    final blocks = b == Brightness.dark ? HxBlocks.night : HxBlocks.day;

    testWidgets('sage shells take the tile colour, $b', (t) async {
      await pumpCard(t, _card(block: HxBlock.sleep), brightness: b);
      expect(wears(t, find.byType(HxCard), blocks.sleep), isTrue);

      await pumpCard(t, _pill(block: HxBlock.body), brightness: b);
      expect(wears(t, find.byType(DashboardPill), blocks.body), isTrue);
    });

    testWidgets('standard shells ignore the block, $b', (t) async {
      for (final (type, plain, blocked) in [
        (HxCard, _card(), _card(block: HxBlock.sleep)),
        (DashboardPill, _pill(), _pill(block: HxBlock.sleep)),
      ]) {
        await pumpCard(t, plain, design: HxDesign.standard, brightness: b);
        final before = _surface(t, find.byType(type));
        await pumpCard(t, blocked, design: HxDesign.standard, brightness: b);
        expect(_surface(t, find.byType(type)), before, reason: '$type');
        expect(before.gradient, isNotNull, reason: '$type');
      }
    });
  }

  testWidgets('a stat tile fill replaces the wash, not the accent', (t) async {
    await pumpCard(t, _tile(fill: HxBlocks.day.food));
    expect(wears(t, find.byType(HxCard), HxBlocks.day.food), isTrue);
    expect(t.widget<Icon>(find.byIcon(Icons.water_drop)).color, _accent);
    final bar = t.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.valueColor!.value, _accent);
  });

  testWidgets('compact card shape still applies to tinted tiles', (t) async {
    const prefs = {'dashboard_card_shape_v1': 'compact'};
    await pumpCard(t, _card(block: HxBlock.sleep), prefs: prefs);
    expect(
      _surface(t, find.byType(HxCard)).borderRadius,
      BorderRadius.circular(16),
    );
    await pumpCard(t, _pill(block: HxBlock.sleep), prefs: prefs);
    expect(
      _surface(t, find.byType(DashboardPill)).borderRadius,
      BorderRadius.circular(16),
    );
  });

  testWidgets('the card mark is a drawing in sage, the icon in standard', (
    t,
  ) async {
    final mark = Builder(
      builder: (context) =>
          cardMark(context, HxDoodleId.coffee, const Icon(Icons.timelapse)),
    );
    await pumpCard(t, mark);
    expect(find.byType(HxDoodle), findsOneWidget);
    expect(find.byIcon(Icons.timelapse), findsNothing);
    await pumpCard(t, mark, design: HxDesign.standard);
    expect(find.byType(HxDoodle), findsNothing);
    expect(find.byIcon(Icons.timelapse), findsOneWidget);
  });
}
