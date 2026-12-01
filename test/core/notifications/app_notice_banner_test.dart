import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/notifications/in_app_notification_overlay.dart';
import 'package:herculex/design_system/theme/app_theme.dart';

/// Mounts the notice host on an iPhone-15-sized screen and shows [message].
Future<void> _showNotice(WidgetTester tester, String message) async {
  tester.view.physicalSize = const Size(1179, 2556);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => InAppNotificationHost(child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => AppNotice.show(
                  context,
                  message,
                  title: "Couldn't sign in",
                  kind: AppNoticeKind.error,
                ),
                child: const Text('trigger'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('trigger'));
  // Past the drop-in, well before the auto-dismiss.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 900));
}

void main() {
  testWidgets('a long message wraps instead of being cut off', (tester) async {
    // Test glyphs are a full em wide, so this wraps to three lines here
    // where a real font needs two.
    const message = 'Apple is switched off. Use email for now.';
    await _showNotice(tester, message);

    final paragraph = tester.renderObject<RenderParagraph>(find.text(message));
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.getSize(find.text(message)).height, greaterThan(30));

    // Let the dismiss timers run out before the test ends.
    await tester.pump(const Duration(seconds: 12));
  });

  testWidgets('a short message stays a one-line pill', (tester) async {
    const message = 'Saved';
    await _showNotice(tester, message);

    final paragraph = tester.renderObject<RenderParagraph>(find.text(message));
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.getSize(find.text(message)).height, lessThan(25));

    await tester.pump(const Duration(seconds: 12));
  });
}
