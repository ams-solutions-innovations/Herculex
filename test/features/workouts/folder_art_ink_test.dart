import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/presentation/views/templates_view.dart';

/// A folder with no colour of its own is painted in the theme's primary.
void main() {
  Future<BuildContext> pump(WidgetTester tester, HxDesign design) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildTheme(
          Brightness.dark,
          AppColorTheme.classicBlue,
          design,
        ),
        home: Builder(
          builder: (context) {
            captured = context;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return captured;
  }

  testWidgets('folder art ink follows the folder fill', (tester) async {
    var context = await pump(tester, HxDesign.sage);
    expect(folderArtInk(context, custom: false), context.hx.onPrimary);
    expect(folderArtInk(context, custom: true), Colors.white);

    context = await pump(tester, HxDesign.standard);
    expect(folderArtInk(context, custom: false), Colors.white);
  });
}
