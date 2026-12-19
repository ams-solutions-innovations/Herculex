import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:herculex/services/platform/alarm_service.dart';

/// iOS 26 and later: Apple's AlarmKit, through a small channel of our own
/// (`ios/Runner/AlarmKitBridge.swift`). It rings with the phone on silent and
/// over a Focus.
///
/// Before iOS 26, or in a build without the native side, [isSupported] is
/// false and the app falls back to a notification (see
/// `PlatformAlarmService`).
class AlarmKitAlarmService implements AlarmService {
  AlarmKitAlarmService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'herculex/alarmkit';

  final MethodChannel _channel;
  bool? _supported;

  /// True on iOS 26 or later with the native side present. Asked once.
  Future<bool> isSupported() async =>
      _supported ??= await _call<bool>('isSupported') ?? false;

  @override
  Future<AlarmKind> kind() async =>
      await isSupported() ? AlarmKind.alarm : AlarmKind.none;

  @override
  Future<AlarmAccess> access() async =>
      _access(await _call<String>('authorizationStatus'));

  @override
  Future<AlarmAccess> requestAccess() async =>
      _access(await _call<String>('requestAuthorization'));

  @override
  Future<AlarmOutcome> schedule(AlarmRequest request) async {
    final ok = await _call<bool>('schedule', {
      'epochMs': request.at.millisecondsSinceEpoch,
      'title': request.title,
      'openLabel': request.openLabel,
      'payload': request.payload,
      'tintHex': request.tintHex,
    });
    return ok == true ? AlarmOutcome.set : AlarmOutcome.refused;
  }

  @override
  Future<void> cancel() async {
    await _call<bool>('cancel');
  }

  @override
  Future<String?> takeOpenedPayload() => _call<String>('takeOpenedPayload');

  AlarmAccess _access(String? status) =>
      status == 'authorized' ? AlarmAccess.granted : AlarmAccess.notGranted;

  /// A missing native side or a refusal reads as "no answer", never as a
  /// crash: the person is never blocked by it.
  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('AlarmKitAlarmService: $method failed (${e.code})');
      return null;
    }
  }
}
