import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/legal/domain/legal_document.dart';
import 'package:herculex/features/legal/presentation/legal_consent_note.dart';
import 'package:herculex/features/legal/presentation/legal_document_view.dart';

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(body: Center(child: LegalConsentNote())),
      ),
    ),
  );
}

LegalDocument _opened(WidgetTester tester) =>
    tester.widget<LegalDocumentView>(find.byType(LegalDocumentView)).document;

void main() {
  testWidgets('tapping Terms opens the bundled Terms of Service', (
    tester,
  ) async {
    await _pump(tester);

    await tester.tapOnText(find.textRange.ofSubstring('Terms'));
    await tester.pumpAndSettle();

    expect(_opened(tester), LegalDocument.terms);
    expect(find.text('Terms of Service for Herculex'), findsOneWidget);
  });

  testWidgets('tapping Privacy Policy opens the bundled Privacy Policy', (
    tester,
  ) async {
    await _pump(tester);

    await tester.tapOnText(find.textRange.ofSubstring('Privacy Policy'));
    await tester.pumpAndSettle();

    expect(_opened(tester), LegalDocument.privacy);
    expect(find.text('Privacy Policy for Herculex'), findsOneWidget);
  });
}
