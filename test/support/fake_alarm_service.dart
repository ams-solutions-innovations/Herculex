import 'package:herculex/services/platform/alarm_service.dart';

/// An [AlarmService] that rings nothing and records what it was asked.
class FakeAlarmService implements AlarmService {
  FakeAlarmService({
    this.alarmKind = AlarmKind.alarm,
    this.granted = true,
    this.grantsOnRequest = true,
  });

  AlarmKind alarmKind;

  /// What [access] answers now; [requestAccess] sets it to [grantsOnRequest].
  bool granted;
  final bool grantsOnRequest;

  AlarmOutcome outcome = AlarmOutcome.set;
  final requests = <AlarmRequest>[];
  var cancels = 0;
  var accessRequests = 0;

  @override
  Future<AlarmKind> kind() async => alarmKind;

  @override
  Future<AlarmAccess> access() async =>
      granted ? AlarmAccess.granted : AlarmAccess.notGranted;

  @override
  Future<AlarmAccess> requestAccess() async {
    accessRequests++;
    granted = grantsOnRequest;
    return access();
  }

  @override
  Future<AlarmOutcome> schedule(AlarmRequest request) async {
    requests.add(request);
    return outcome;
  }

  @override
  Future<void> cancel() async => cancels++;

  @override
  Future<String?> takeOpenedPayload() async => null;
}
