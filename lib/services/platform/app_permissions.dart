import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:permission_handler/permission_handler.dart';

/// A group of access the phone app asks the person for, in the order
/// onboarding shows them.
enum AppPermission {
  notifications,
  camera,

  /// Microphone and speech recognition, for logging food by voice.
  voice,

  /// Apple Health or Health Connect.
  health,
  calendar,

  /// "Display over other apps", for the workout bubble. Android only.
  overlay,
}

/// What the app may ask the operating system for. Behind an interface so the
/// screens that ask can be tested without platform channels.
abstract interface class AppPermissions {
  /// The groups onboarding offers on this platform.
  List<AppPermission> get onboardingPermissions;

  Future<bool> isGranted(AppPermission permission);

  /// Shows the system prompt, if the system still has one to show. True when
  /// access is granted afterwards.
  Future<bool> request(AppPermission permission);
}

/// The real thing. Health, calendar and the overlay check go through the
/// paths those features already use, so onboarding and the in-feature
/// buttons can't disagree.
class DeviceAppPermissions implements AppPermissions {
  DeviceAppPermissions({
    required PlatformCapabilities capabilities,
    required this.requestHealth,
    required this.healthGranted,
    required this.requestCalendar,
    required this.calendarGranted,
    required this.overlayGranted,
    Future<PermissionStatus> Function(Permission)? requestOs,
    Future<PermissionStatus> Function(Permission)? osStatus,
  }) : _capabilities = capabilities,
       _requestOs = requestOs ?? ((p) => p.request()),
       _osStatus = osStatus ?? ((p) => p.status);

  final PlatformCapabilities _capabilities;
  final Future<bool> Function() requestHealth;
  final Future<bool> Function() healthGranted;
  final Future<bool> Function() requestCalendar;
  final Future<bool> Function() calendarGranted;
  final Future<bool> Function() overlayGranted;
  final Future<PermissionStatus> Function(Permission) _requestOs;
  final Future<PermissionStatus> Function(Permission) _osStatus;

  @override
  List<AppPermission> get onboardingPermissions {
    if (_capabilities.isWeb) return const [];
    return [
      for (final permission in AppPermission.values)
        if (permission != AppPermission.overlay || _capabilities.isAndroid)
          permission,
    ];
  }

  @override
  Future<bool> isGranted(AppPermission permission) => _guard(() async {
    return switch (permission) {
      AppPermission.notifications => _isOsGranted(Permission.notification),
      AppPermission.camera => _isOsGranted(Permission.camera),
      AppPermission.voice =>
        await _isOsGranted(Permission.microphone) &&
            await _isOsGranted(Permission.speech),
      AppPermission.health => healthGranted(),
      AppPermission.calendar => calendarGranted(),
      AppPermission.overlay => overlayGranted(),
    };
  });

  @override
  Future<bool> request(AppPermission permission) => _guard(() async {
    switch (permission) {
      case AppPermission.notifications:
        return _askOs(Permission.notification);
      case AppPermission.camera:
        return _askOs(Permission.camera);
      case AppPermission.voice:
        return await _askOs(Permission.microphone) &&
            await _askOs(Permission.speech);
      case AppPermission.health:
        return requestHealth();
      case AppPermission.calendar:
        return requestCalendar();
      case AppPermission.overlay:
        // Opens a system screen; what the request call reports can be stale,
        // so read the switch back the way the bubble itself does.
        await _requestOs(Permission.systemAlertWindow);
        return overlayGranted();
    }
  });

  Future<bool> _askOs(Permission permission) async =>
      (await _requestOs(permission)).isGranted;

  Future<bool> _isOsGranted(Permission permission) async =>
      (await _osStatus(permission)).isGranted;

  /// A missing or failing platform channel must never block the person: it
  /// reads as "not granted", and the in-feature buttons stay available.
  Future<bool> _guard(Future<bool> Function() body) async {
    try {
      return await body();
    } catch (_) {
      return false;
    }
  }
}
