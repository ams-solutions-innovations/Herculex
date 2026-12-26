import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/programs/application/marketplace_providers.dart';
import 'package:herculex/features/programs/presentation/views/program_marketplace_view.dart';

void main() {
  testWidgets(
    'filter pills scroll to the screen edge, not to the page margin',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [presetCatalogProvider.overrideWith((ref) async => [])],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const ProgramMarketplaceView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final row = tester.widget<ListView>(
        find.byWidgetPredicate(
          (w) => w is ListView && w.scrollDirection == Axis.horizontal,
        ),
      );
      expect(row.clipBehavior, Clip.none);
    },
  );
}
