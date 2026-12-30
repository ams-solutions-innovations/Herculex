import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

void main() {
  test('only simplified looks show doodles', () {
    expect(HxLook.standard.showsDoodles, isFalse);
    expect(HxLook.sage.showsDoodles, isTrue);
    expect(HxLook.of(HxDesign.standard).showsDoodles, isFalse);
    expect(HxLook.of(HxDesign.sage).showsDoodles, isTrue);
  });

  test('only simplified looks use the calm home', () {
    expect(HxLook.standard.calmHome, isFalse);
    expect(HxLook.sage.calmHome, isTrue);
    expect(HxLook.of(HxDesign.standard).calmHome, isFalse);
    expect(HxLook.of(HxDesign.sage).calmHome, isTrue);
  });

  test('only simplified looks use insight notes', () {
    expect(HxLook.standard.insightNotes, isFalse);
    expect(HxLook.sage.insightNotes, isTrue);
  });

  test('HxLook.of picks the design', () {
    expect(HxLook.of(HxDesign.standard).fontDisplay, 'SpaceGrotesk');
    expect(HxLook.of(HxDesign.sage).fontDisplay, 'Outfit');
    expect(HxLook.of(HxDesign.sage).fontBody, 'Inter');
    expect(HxLook.of(HxDesign.sage).useGlass, isFalse);
    expect(HxLook.of(HxDesign.sage).cardRadius, 26);
  });

  test('Sage font files are bundled and declared', () {
    for (final f in [
      'Outfit-Variable.ttf',
      'Inter-Variable.ttf',
      'OFL-Outfit.txt',
      'OFL-Inter.txt',
      'PlusJakartaSans-Variable.ttf',
      'OFL-PlusJakartaSans.txt',
      'Figtree-Variable.ttf',
      'OFL-Figtree.txt',
    ]) {
      expect(File('assets/fonts/$f').existsSync(), isTrue, reason: f);
    }
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('family: Outfit'));
    expect(pubspec, contains('family: Inter'));
    expect(pubspec, contains('family: PlusJakartaSans'));
    expect(pubspec, contains('family: Figtree'));
  });

  testWidgets('context.hxLook falls back to standard without the extension', (
    t,
  ) async {
    late HxLook seen;
    await t.pumpWidget(
      Builder(
        builder: (c) {
          seen = c.hxLook;
          return const SizedBox();
        },
      ),
    );
    expect(seen, same(HxLook.standard));
  });
}
