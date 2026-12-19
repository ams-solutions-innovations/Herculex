/// What the phone does when the wake-up time comes.
enum AlarmKind {
  /// Rings with the phone on silent and over a Focus: AlarmKit on iOS 26 and
  /// later, an exact alarm-clock alarm on Android.
  alarm,

  /// An ordinary notification. It does not ring through silent mode, and the
  /// screen that offers it says so.
  reminder,

  /// This build cannot set one (the web, a desktop).
  none,
}

/// Whether the phone has agreed to the alarm. A refusal never blocks the
/// screen: the person can still see the time and set a clock alarm elsewhere.
enum AlarmAccess { granted, notGranted }

/// How setting the alarm turned out.
enum AlarmOutcome {
  /// Set for that minute.
  set,

  /// Set, but the phone would not take an exact time: it may arrive a few
  /// minutes late.
  setApproximately,

  /// Not set.
  refused,
}

/// One wake-up, as the person confirmed it.
class AlarmRequest {
  const AlarmRequest({
    required this.at,
    required this.title,
    required this.body,
    required this.openLabel,
    required this.payload,
    this.tintHex,
  });

  /// The moment it goes off.
  final DateTime at;

  /// The big line on the alarm or the notification.
  final String title;

  /// The notification's second line.
  final String body;

  /// The label of the button that opens the app from an alarm.
  final String openLabel;

  /// What opening it hands back to the app (a check-in payload).
  final String payload;

  /// `#RRGGBB` for the alarm's accent, from a theme token.
  final String? tintHex;
}

/// One wake-up alarm at a time. Setting a new one replaces the old one.
abstract interface class AlarmService {
  Future<AlarmKind> kind();

  Future<AlarmAccess> access();

  /// Shows the system prompt, if there is one to show. The access afterwards.
  Future<AlarmAccess> requestAccess();

  Future<AlarmOutcome> schedule(AlarmRequest request);

  Future<void> cancel();

  /// The payload of an alarm the person opened the app from, once. Null when
  /// the app was not opened from an alarm.
  Future<String?> takeOpenedPayload();
}

/// For builds that cannot set an alarm.
class NoAlarmService implements AlarmService {
  const NoAlarmService();

  @override
  Future<AlarmKind> kind() async => AlarmKind.none;

  @override
  Future<AlarmAccess> access() async => AlarmAccess.notGranted;

  @override
  Future<AlarmAccess> requestAccess() async => AlarmAccess.notGranted;

  @override
  Future<AlarmOutcome> schedule(AlarmRequest request) async =>
      AlarmOutcome.refused;

  @override
  Future<void> cancel() async {}

  @override
  Future<String?> takeOpenedPayload() async => null;
}
