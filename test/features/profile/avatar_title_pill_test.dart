import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/profile/presentation/widgets/avatar_title_pill.dart';

void main() {
  testWidgets('a long avatar title wraps inside its pill', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildTheme(
          Brightness.light,
          AppColorTheme.classicBlue,
          HxDesign.sage,
        ),
        home: const Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: Center(
                child: AvatarTitlePill(
                  name: 'Atlas',
                  title: 'Titan of the Celestial Sphere & Endurance',
                  accent: Color(0xFF8A6A3B),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    final pill = tester.getRect(find.byType(AvatarTitlePill));
    final text = tester.getRect(find.textContaining('Atlas'));
    expect(pill.width, lessThanOrEqualTo(320));
    expect(pill.right - text.right, greaterThanOrEqualTo(12));
  });
}
