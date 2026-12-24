import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/system_ui.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The clock and battery must stay readable on every screen: dark icons on a
/// light page, light icons on a dark one.
void main() {
  /// iOS reads `statusBarBrightness`: the brightness of the bar *behind* the
  /// icons, so a light bar means dark icons.
  Brightness? barBehindIcons() => SystemChrome.latestStyle?.statusBarBrightness;

  Widget app(Brightness brightness, Widget home) => MaterialApp(
    theme: AppTheme.buildTheme(
      brightness,
      AppColorTheme.classicBlue,
      HxDesign.sage,
    ),
    builder: (context, child) => ThemedSystemBars(child: child!),
    home: home,
  );

  void phone(WidgetTester tester) {
    tester.view.padding = const FakeViewPadding(top: 141);
    addTearDown(tester.view.reset);
  }

  for (final brightness in Brightness.values) {
    testWidgets('a transparent app bar follows the ${brightness.name} theme', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(
        app(
          brightness,
          Scaffold(appBar: AppBar(backgroundColor: Colors.transparent)),
        ),
      );
      await tester.pumpAndSettle();

      expect(barBehindIcons(), brightness);
    });
  }

  testWidgets('a screen without an app bar does not inherit white icons', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(app(Brightness.light, const Scaffold()));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.black,
            systemOverlayStyle: SystemUiOverlayStyle.light,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(barBehindIcons(), Brightness.dark, reason: 'black bar, white icons');

    navigator.pop();
    await tester.pumpAndSettle();

    expect(barBehindIcons(), Brightness.light);
  });

  test('every black app bar asks for white icons itself', () {
    final missing = <String>[];
    for (final path in const [
      'lib/features/buddy/presentation/buddy_join_scanner_view.dart',
      'lib/features/nutrition/presentation/views/barcode_scanner_view.dart',
    ]) {
      final source = File(path).readAsStringSync();
      final bars = 'appBar: AppBar('.allMatches(source).length;
      final styled = 'systemOverlayStyle: SystemUiOverlayStyle.light'
          .allMatches(source)
          .length;
      if (bars != styled) missing.add('$path: $bars bars, $styled styled');
    }
    expect(missing, isEmpty);
  });
}
