import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/notifications/in_app_notification_controller.dart';
import 'package:herculex/services/platform/image_pick_guard.dart';
import 'package:image_picker/image_picker.dart';

Future<(ProviderContainer, BuildContext)> _pump(WidgetTester tester) async {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  late BuildContext context;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    ),
  );
  return (container, context);
}

void main() {
  for (final (code, what) in [
    ('camera_access_denied', 'Camera'),
    ('camera_access_restricted', 'Camera'),
    ('photo_access_denied', 'Photo'),
    ('photo_access_restricted', 'Photo'),
  ]) {
    testWidgets('$code becomes a notice with a way to Settings', (
      tester,
    ) async {
      final (container, context) = await _pump(tester);
      var opened = 0;

      final picked = await pickOrExplain<XFile>(
        AppNotice.of(context),
        () async => throw PlatformException(code: code),
        openSettings: () async => opened++ == 0,
      );

      expect(picked, isNull);
      final notice = container
          .read(inAppNotificationControllerProvider)
          .current!;
      expect(notice.value, contains(what));
      expect(notice.actionLabel, 'Open Settings');
      notice.onAction!();
      expect(opened, 1);
      await tester.pump(const Duration(seconds: 12));
    });
  }

  testWidgets('a picked image and a cancel pass straight through', (
    tester,
  ) async {
    final (container, context) = await _pump(tester);
    final file = XFile('a.jpg');

    expect(
      await pickOrExplain<XFile>(AppNotice.of(context), () async => file),
      same(file),
    );
    expect(
      await pickOrExplain<XFile>(AppNotice.of(context), () async => null),
      isNull,
    );
    expect(container.read(inAppNotificationControllerProvider).current, isNull);
  });

  testWidgets('other picker failures are not swallowed', (tester) async {
    final (_, context) = await _pump(tester);

    await expectLater(
      pickOrExplain<XFile>(
        AppNotice.of(context),
        () async => throw PlatformException(code: 'already_active'),
      ),
      throwsA(isA<PlatformException>()),
    );
  });
}
