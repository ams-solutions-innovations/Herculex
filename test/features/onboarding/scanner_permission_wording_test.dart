import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/buddy/presentation/buddy_join_scanner_view.dart';
import 'package:herculex/features/nutrition/presentation/views/barcode_scanner_view.dart';
import 'package:permission_handler/permission_handler.dart';

/// The permission_handler platform channel: records every call.
class _Os {
  _Os(this.status, {this.afterRequest});

  PermissionStatus status;
  final PermissionStatus? afterRequest;
  final calls = <String>[];

  void install(WidgetTester tester) {
    const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'requestPermissions') {
        status = afterRequest ?? status;
        return {Permission.camera.value: status.index};
      }
      if (call.method == 'openAppSettings') return true;
      return status.index;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }
}

Future<void> _pump(WidgetTester tester, Widget view) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(child: MaterialApp(home: view)));
  await tester.pumpAndSettle();
}

void main() {
  final scanners = <String, Widget Function()>{
    'the barcode scanner': () => const BarcodeScannerView(),
    'the buddy scanner': () => const BuddyJoinScannerView(),
  };

  for (final MapEntry(key: name, value: build) in scanners.entries) {
    testWidgets('$name asks behind one Continue button', (tester) async {
      final os = _Os(
        PermissionStatus.denied,
        afterRequest: PermissionStatus.permanentlyDenied,
      )..install(tester);
      await _pump(tester, build());

      expect(find.text('CONTINUE'), findsOneWidget);
      expect(find.textContaining('GRANT'), findsNothing);
      expect(find.textContaining('SETTINGS'), findsNothing);

      await tester.tap(find.text('CONTINUE'));
      await tester.pumpAndSettle();

      expect(os.calls, contains('requestPermissions'));
      // A refusal must not throw the person into Settings by itself.
      expect(os.calls, isNot(contains('openAppSettings')));
    });

    testWidgets('$name offers Settings only after a refusal', (tester) async {
      final os = _Os(PermissionStatus.permanentlyDenied)..install(tester);
      await _pump(tester, build());

      expect(find.text('CONTINUE'), findsNothing);
      expect(find.textContaining('GRANT'), findsNothing);

      await tester.tap(find.textContaining('SETTINGS'));
      await tester.pumpAndSettle();

      expect(os.calls, contains('openAppSettings'));
    });
  }
}
