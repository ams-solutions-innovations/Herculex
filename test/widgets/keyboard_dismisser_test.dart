import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/keyboard_dismisser.dart';

/// iOS number pads have no return key, so without an app-wide way out an open
/// keypad cannot be closed.
void main() {
  const keyboardHeight = 300.0;

  Widget host({required bool showDoneBar, required Widget body}) => MaterialApp(
    builder: (context, child) =>
        KeyboardDismisser(showDoneBar: showDoneBar, child: child!),
    home: Scaffold(body: body),
  );

  Future<void> showKeyboard(WidgetTester tester) async {
    addTearDown(tester.view.reset);
    tester.view.viewInsets = FakeViewPadding(
      bottom: keyboardHeight * tester.view.devicePixelRatio,
    );
    await tester.pumpAndSettle();
  }

  Future<void> hideKeyboard(WidgetTester tester) async {
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
  }

  double screenHeight(WidgetTester tester) =>
      tester.view.physicalSize.height / tester.view.devicePixelRatio;

  testWidgets('a tap on empty space closes the keyboard', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      host(
        showDoneBar: false,
        body: Align(
          alignment: Alignment.topCenter,
          child: TextField(focusNode: focus),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focus.hasFocus, isTrue);

    await tester.tapAt(const Offset(200, 400));
    await tester.pump();

    expect(focus.hasFocus, isFalse);
  });

  testWidgets('a tap on the field itself keeps the keyboard', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      host(showDoneBar: true, body: TextField(focusNode: focus)),
    );
    await tester.tap(find.byType(TextField));
    await showKeyboard(tester);

    await tester.tap(find.byType(TextField));
    await tester.pump();

    expect(focus.hasFocus, isTrue);
  });

  testWidgets(
    'a number field on iPhone gets Done, and Done closes the keyboard',
    (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        host(
          showDoneBar: true,
          body: TextField(focusNode: focus, keyboardType: TextInputType.number),
        ),
      );
      expect(find.text('Done'), findsNothing);

      await tester.tap(find.byType(TextField));
      await showKeyboard(tester);
      expect(find.text('Done'), findsOneWidget);
      // The bar sits directly on the keyboard.
      expect(
        tester.getRect(find.byKey(KeyboardDismisser.barKey)).bottom,
        screenHeight(tester) - keyboardHeight,
      );
      expect(
        tester.getSize(find.byKey(KeyboardDismisser.barKey)).height,
        KeyboardDismisser.barHeight,
      );

      await tester.tap(find.text('Done'));
      await tester.pump();

      expect(focus.hasFocus, isFalse);
    },
  );

  testWidgets('content moves above the Done bar', (tester) async {
    await tester.pumpWidget(
      host(
        showDoneBar: true,
        body: Column(
          children: [
            const TextField(),
            const Spacer(),
            ElevatedButton(onPressed: () {}, child: const Text('Save')),
          ],
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await showKeyboard(tester);

    expect(
      tester.getRect(find.byType(ElevatedButton)).bottom,
      lessThanOrEqualTo(
        screenHeight(tester) - keyboardHeight - KeyboardDismisser.barHeight,
      ),
    );
  });

  testWidgets('a sheet keeps Cancel and Save above the Done bar', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        showDoneBar: true,
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (sheet) => Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(sheet).viewInsets.bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const TextField(autofocus: true),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () {},
                          child: const Text('Cancel'),
                        ),
                        TextButton(onPressed: () {}, child: const Text('Save')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await showKeyboard(tester);

    final limit =
        screenHeight(tester) - keyboardHeight - KeyboardDismisser.barHeight;
    for (final label in ['Cancel', 'Save']) {
      expect(
        tester.getRect(find.widgetWithText(TextButton, label)).bottom,
        lessThanOrEqualTo(limit),
        reason: label,
      );
    }
    // Closing the keyboard from the bar leaves the sheet open.
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('no bar when showDoneBar is false', (tester) async {
    await tester.pumpWidget(host(showDoneBar: false, body: const TextField()));
    await tester.tap(find.byType(TextField));
    await showKeyboard(tester);

    expect(find.text('Done'), findsNothing);
    final inset = MediaQuery.of(
      tester.element(find.byType(Scaffold)),
    ).viewInsets.bottom;
    expect(inset, keyboardHeight);
  });

  testWidgets('a button tapped while typing still gets the tap', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      host(
        showDoneBar: true,
        body: Column(
          children: [
            const TextField(),
            ElevatedButton(onPressed: () => taps++, child: const Text('Add')),
          ],
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await showKeyboard(tester);

    await tester.tap(find.text('Add'));
    await tester.pump();

    expect(taps, 1);
  });

  testWidgets('typed text and focus survive the bar appearing', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      host(showDoneBar: true, body: TextField(focusNode: focus)),
    );
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '82,5');
    final before = tester.state(find.byType(EditableText));

    await showKeyboard(tester);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('82,5'), findsOneWidget);
    expect(focus.hasFocus, isTrue);
    expect(tester.state(find.byType(EditableText)), same(before));

    await hideKeyboard(tester);
    expect(find.text('Done'), findsNothing);
    expect(find.text('82,5'), findsOneWidget);
    expect(tester.state(find.byType(EditableText)), same(before));
  });
}
