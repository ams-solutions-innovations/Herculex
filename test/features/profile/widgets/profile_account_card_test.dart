import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/auth/domain/auth_session.dart';
import 'package:herculex/features/profile/presentation/widgets/profile_account_card.dart';

void main() {
  testWidgets('a long email stays whole on one line on a phone', (
    tester,
  ) async {
    // It used to wrap mid-address: "…@gmail.c" / "om".
    const email = 'aleksandar.bojic2799@gmail.com';
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(
            (ref) => Stream.value(
              const AuthSession(
                uid: 'u1',
                provider: AuthProvider.emailPassword,
                email: email,
                isEmailVerified: true,
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: ProfileAccountCard(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final paragraph = tester.renderObject<RenderParagraph>(find.text(email));
    final oneLine = paragraph.getFullHeightForCaret(
      const TextPosition(offset: 0),
    );
    expect(paragraph.size.height, closeTo(oneLine, 1));
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.getRect(find.text(email)).right, lessThanOrEqualTo(340));
  });
}
