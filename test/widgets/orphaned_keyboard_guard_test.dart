import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/keyboard_dismisser.dart';
import 'package:herculex/design_system/components/orphaned_keyboard_guard.dart';

/// iOS 26 opens the keyboard again after a switch to another app, while no
/// field has the focus (flutter/flutter#189051).
void main() {
  late FocusNode focus;

  setUp(() => focus = FocusNode());
  tearDown(() => focus.dispose());

  Future<void> pumpApp(WidgetTester tester, {bool enabled = true}) =>
      tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => OrphanedKeyboardGuard(
            enabled: enabled,
            child: KeyboardDismisser(showDoneBar: true, child: child!),
          ),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: TextField(focusNode: focus),
            ),
          ),
        ),
      );

  void lifecycle(WidgetTester tester, List<AppLifecycleState> states) {
    for (final state in states) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  void keyboard(WidgetTester tester, double height) {
    addTearDown(tester.view.reset);
    tester.view.viewInsets = FakeViewPadding(
      bottom: height * tester.view.devicePixelRatio,
    );
  }

  List<String> closing(WidgetTester tester) => [
    for (final call in tester.testTextInput.log)
      if (call.method == 'TextInput.clearClient' ||
          call.method == 'TextInput.hide')
        call.method,
  ];

  const away = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  const back = [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];
  const closed = ['TextInput.clearClient', 'TextInput.hide'];

  Future<void> loseFocusOnTheWayOut(WidgetTester tester) async {
    await tester.tap(find.byType(TextField));
    await tester.pump();
    // What the engine sends when iOS takes the keyboard away.
    tester.testTextInput.closeConnection();
    await tester.pump();
    expect(focus.hasFocus, isFalse);
    tester.testTextInput.log.clear();
  }

  testWidgets('leaving the app with a keyboard nobody owns closes it', (
    tester,
  ) async {
    await pumpApp(tester);
    await loseFocusOnTheWayOut(tester);
    lifecycle(tester, away);
    expect(closing(tester), containsAllInOrder(closed));
    lifecycle(tester, back);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a keyboard that comes back after the return is closed', (
    tester,
  ) async {
    await pumpApp(tester);
    await loseFocusOnTheWayOut(tester);
    lifecycle(tester, [...away, ...back]);
    tester.testTextInput.log.clear();

    keyboard(tester, 300);
    await tester.pump();
    expect(closing(tester), closed);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a field that kept its focus keeps its keyboard', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    tester.testTextInput.log.clear();
    lifecycle(tester, [...away, ...back]);
    keyboard(tester, 300);
    await tester.pump();
    expect(closing(tester), isEmpty);
    expect(focus.hasFocus, isTrue);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Done and a tap on empty space close it too', (tester) async {
    await pumpApp(tester, enabled: false);
    keyboard(tester, 300);
    await tester.pump();
    tester.testTextInput.log.clear();

    await tester.tap(find.text('Done'));
    expect(closing(tester), closed);
    tester.testTextInput.log.clear();
    await tester.tapAt(const Offset(200, 200));
    expect(closing(tester), closed);
  });

  testWidgets('other platforms are left alone', (tester) async {
    await pumpApp(tester, enabled: false);
    await loseFocusOnTheWayOut(tester);
    lifecycle(tester, [...away, ...back]);
    expect(closing(tester), isEmpty);
  });
}
