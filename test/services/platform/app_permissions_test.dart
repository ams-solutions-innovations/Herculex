import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/services/platform/app_permissions.dart';
import 'package:permission_handler/permission_handler.dart';

const _ios = PlatformCapabilities(isWeb: false, platform: TargetPlatform.iOS);
const _android = PlatformCapabilities(
  isWeb: false,
  platform: TargetPlatform.android,
);

class _Os {
  final requested = <Permission>[];
  final statuses = <Permission, PermissionStatus>{};
  Object? failure;

  Future<PermissionStatus> request(Permission p) async {
    if (failure != null) throw failure!;
    requested.add(p);
    return statuses[p] ?? PermissionStatus.granted;
  }

  Future<PermissionStatus> status(Permission p) async {
    if (failure != null) throw failure!;
    return statuses[p] ?? PermissionStatus.denied;
  }
}

class _Delegate {
  _Delegate({this.answer = true});

  bool answer;
  var requests = 0;

  Future<bool> request() async {
    requests++;
    return answer;
  }

  Future<bool> granted() async => answer;
}

DeviceAppPermissions _permissions(
  PlatformCapabilities caps, {
  _Os? os,
  _Delegate? health,
  _Delegate? calendar,
  _Delegate? overlay,
}) {
  final o = os ?? _Os();
  final h = health ?? _Delegate();
  final c = calendar ?? _Delegate();
  final v = overlay ?? _Delegate();
  return DeviceAppPermissions(
    capabilities: caps,
    requestOs: o.request,
    osStatus: o.status,
    requestHealth: h.request,
    healthGranted: h.granted,
    requestCalendar: c.request,
    calendarGranted: c.granted,
    overlayGranted: v.granted,
  );
}

void main() {
  group('onboarding permissions per platform', () {
    test('iPhone asks for every group except the Android overlay', () {
      expect(_permissions(_ios).onboardingPermissions, [
        AppPermission.notifications,
        AppPermission.camera,
        AppPermission.voice,
        AppPermission.health,
        AppPermission.calendar,
      ]);
    });

    test('Android also asks for the workout bubble overlay', () {
      expect(_permissions(_android).onboardingPermissions, [
        ...AppPermission.values,
      ]);
      expect(AppPermission.values.last, AppPermission.overlay);
    });

    test('the web asks for nothing', () {
      expect(
        _permissions(const PlatformCapabilities.web()).onboardingPermissions,
        isEmpty,
      );
    });
  });

  group('request', () {
    test('notifications and camera go to the system dialog', () async {
      final os = _Os();
      final permissions = _permissions(_ios, os: os);

      expect(await permissions.request(AppPermission.notifications), isTrue);
      expect(await permissions.request(AppPermission.camera), isTrue);

      expect(os.requested, [Permission.notification, Permission.camera]);
    });

    test('voice needs both the microphone and speech recognition', () async {
      final os = _Os()..statuses[Permission.speech] = PermissionStatus.denied;
      final permissions = _permissions(_ios, os: os);

      expect(await permissions.request(AppPermission.voice), isFalse);
      expect(os.requested, [Permission.microphone, Permission.speech]);
    });

    test('a refused microphone does not go on to ask for speech', () async {
      final os = _Os()
        ..statuses[Permission.microphone] = PermissionStatus.permanentlyDenied;
      final permissions = _permissions(_ios, os: os);

      expect(await permissions.request(AppPermission.voice), isFalse);
      expect(os.requested, [Permission.microphone]);
    });

    test('health and calendar use their own request paths', () async {
      final os = _Os();
      final health = _Delegate();
      final calendar = _Delegate(answer: false);
      final permissions = _permissions(
        _ios,
        os: os,
        health: health,
        calendar: calendar,
      );

      expect(await permissions.request(AppPermission.health), isTrue);
      expect(await permissions.request(AppPermission.calendar), isFalse);

      expect(health.requests, 1);
      expect(calendar.requests, 1);
      expect(os.requested, isEmpty);
    });

    test('the overlay opens the system screen and reads it back', () async {
      final os = _Os()
        ..statuses[Permission.systemAlertWindow] = PermissionStatus.denied;
      // The user switched it on in the system screen: the native check wins
      // over whatever the request call reported.
      final permissions = _permissions(_android, os: os, overlay: _Delegate());

      expect(await permissions.request(AppPermission.overlay), isTrue);
      expect(os.requested, [Permission.systemAlertWindow]);
    });

    test('a platform failure counts as not granted', () async {
      final os = _Os()..failure = StateError('no channel');
      final permissions = _permissions(_ios, os: os);

      expect(await permissions.request(AppPermission.camera), isFalse);
      expect(await permissions.isGranted(AppPermission.camera), isFalse);
    });
  });

  test('isGranted reads the status without asking', () async {
    final os = _Os()..statuses[Permission.camera] = PermissionStatus.granted;
    final permissions = _permissions(_ios, os: os);

    expect(await permissions.isGranted(AppPermission.camera), isTrue);
    expect(await permissions.isGranted(AppPermission.notifications), isFalse);
    expect(os.requested, isEmpty);
  });
}
