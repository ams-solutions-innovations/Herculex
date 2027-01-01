import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/app_theme.dart';

/// The fade-on-scroll header is the shell's whole reason to exist, so its
/// direction handling is pinned down here.
void main() {
  Widget harness({
    Widget? pinnedBottom,
    Widget? dockedBottom,
    List<Widget> actions = const [],
    int itemCount = 30,
  }) => MaterialApp(
    theme: AppTheme.darkTheme,
    home: HxScreenShell(
      title: 'Calorie Trends',
      pinnedBottom: pinnedBottom,
      dockedBottom: dockedBottom,
      actions: actions,
      children: [
        for (var i = 0; i < itemCount; i++)
          SizedBox(height: 100, child: Text('item $i')),
      ],
    ),
  );

  /// Opacity the floating header is currently rendered at.
  double headerOpacity(WidgetTester tester) {
    final finder = find
        .ancestor(of: find.byType(HxBackButton), matching: find.byType(Opacity))
        .first;
    return tester.widget<Opacity>(finder).opacity;
  }

  /// Opacity the title in the header is currently rendered at.
  double titleOpacity(WidgetTester tester) {
    final finder = find
        .ancestor(
          of: find.text('Calorie Trends'),
          matching: find.byType(AnimatedOpacity),
        )
        .first;
    return tester.widget<AnimatedOpacity>(finder).opacity;
  }

  /// Opacity the actions in the header are currently rendered at.
  double actionsOpacity(WidgetTester tester) {
    final finder = find
        .ancestor(
          of: find.byIcon(Icons.edit),
          matching: find.byType(AnimatedOpacity),
        )
        .first;
    return tester.widget<AnimatedOpacity>(finder).opacity;
  }

  Future<void> scroll(WidgetTester tester, double dy) async {
    await tester.drag(find.byType(CustomScrollView), Offset(0, dy));
    await tester.pumpAndSettle();
  }

  testWidgets('renders the title and a back affordance', (tester) async {
    await tester.pumpWidget(harness());

    expect(find.text('Calorie Trends'), findsOneWidget);
    expect(find.byType(HxBackButton), findsOneWidget);
    expect(headerOpacity(tester), 1.0);
    expect(titleOpacity(tester), 1.0);
  });

  testWidgets('a docked action stays below the scroll viewport', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        dockedBottom: FilledButton(
          onPressed: () {},
          child: const Text('Log Bodyweight'),
        ),
      ),
    );
    final bar = find.widgetWithText(FilledButton, 'Log Bodyweight');
    final bottom = tester.getTopLeft(bar).dy;
    expect(
      tester.getRect(find.byType(CustomScrollView)).bottom,
      lessThan(bottom),
    );
    await scroll(tester, -500);
    expect(tester.getTopLeft(bar).dy, bottom);
  });

  testWidgets('reserves title space for every header action', (tester) async {
    await tester.pumpWidget(
      harness(
        actions: [
          IconButton(icon: const Icon(Icons.edit), onPressed: () {}),
          IconButton(icon: const Icon(Icons.delete), onPressed: () {}),
        ],
      ),
    );

    final titlePadding = find
        .ancestor(
          of: find.text('Calorie Trends'),
          matching: find.byType(Padding),
        )
        .first;
    expect(
      tester.widget<Padding>(titlePadding).padding,
      const EdgeInsets.only(left: 56, right: 112),
    );
    expect(actionsOpacity(tester), 1.0);
  });

  testWidgets('header actions hide on scroll down and return at top', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        actions: [IconButton(icon: const Icon(Icons.edit), onPressed: () {})],
      ),
    );

    expect(actionsOpacity(tester), 1.0);

    // Scroll down: actions fade out and are ignored
    await scroll(tester, -600);
    expect(actionsOpacity(tester), 0.0);

    // Return to top: actions are restored
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(actionsOpacity(tester), 1.0);
  });

  testWidgets('header hides on scroll down and returns on scroll up', (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    expect(headerOpacity(tester), 1.0);
    expect(titleOpacity(tester), 1.0);

    // Scrolling down (dragging content up) hides the header.
    await scroll(tester, -600);
    expect(headerOpacity(tester), 0.0);

    // Scrolling back up returns header (back button visible), but title stays hidden mid-page.
    await scroll(tester, 120);
    expect(headerOpacity(tester), 1.0);
    expect(titleOpacity(tester), 0.0);

    // Scrolling back to the very top restores title visibility.
    await scroll(tester, 600);
    expect(headerOpacity(tester), 1.0);
    expect(titleOpacity(tester), 1.0);
  });

  testWidgets('header stays hidden while scrolling further down', (
    tester,
  ) async {
    await tester.pumpWidget(harness());

    await scroll(tester, -400);
    expect(headerOpacity(tester), 0.0);
    await scroll(tester, -400);
    expect(headerOpacity(tester), 0.0);
  });

  testWidgets('a drag under the threshold does not flicker the header', (
    tester,
  ) async {
    await tester.pumpWidget(harness());

    // Below the 12px threshold: ballistic jitter must not toggle the header.
    await scroll(tester, -8);
    expect(headerOpacity(tester), 1.0);
  });

  testWidgets('returning to the top always shows the header and title', (
    tester,
  ) async {
    await tester.pumpWidget(harness());

    await scroll(tester, -600);
    expect(headerOpacity(tester), 0.0);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(headerOpacity(tester), 1.0);
    expect(titleOpacity(tester), 1.0);
  });

  testWidgets('a page shorter than the viewport keeps its header and title', (
    tester,
  ) async {
    await tester.pumpWidget(harness(itemCount: 1));

    await scroll(tester, -300);
    expect(headerOpacity(tester), 1.0);
    expect(titleOpacity(tester), 1.0);
  });

  testWidgets('pinnedBottom stays on screen while the header hides', (
    tester,
  ) async {
    await tester.pumpWidget(harness(pinnedBottom: const Text('START FAST')));

    expect(find.text('START FAST'), findsOneWidget);
    await scroll(tester, -600);
    expect(headerOpacity(tester), 0.0);
    expect(find.text('START FAST'), findsOneWidget);
  });

  testWidgets('content scrolled under the status bar is covered', (
    tester,
  ) async {
    // An iPhone's clock and battery area.
    tester.view.padding = const FakeViewPadding(top: 177);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(harness());

    final scrim = find.byKey(const ValueKey('hx-status-bar-scrim'));
    double opacity() => tester.widget<AnimatedOpacity>(scrim).opacity;
    expect(opacity(), 0, reason: 'nothing is under it at the top');

    await scroll(tester, -300);
    expect(opacity(), 1);
    expect(tester.getTopLeft(scrim), Offset.zero);
    expect(tester.getSize(scrim).height, greaterThanOrEqualTo(177 / 3));

    await scroll(tester, 300);
    expect(opacity(), 0);
  });
}
