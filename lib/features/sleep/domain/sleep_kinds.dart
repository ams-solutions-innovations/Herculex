/// The `health_samples.kind` values that describe a night.
abstract final class SleepKinds {
  static const hours = 'sleep_hours';
  static const deep = 'sleep_deep';
  static const rem = 'sleep_rem';
  static const light = 'sleep_light';
  static const awake = 'sleep_awake';
  static const bedtime = 'sleep_bedtime_epoch_ms';
  static const wakeTime = 'sleep_waketime_epoch_ms';

  /// Present on a night the user entered themselves.
  static const manual = 'sleep_manual';

  static const stages = [deep, rem, light, awake];

  /// Everything about a night besides its total and who entered it.
  static const detail = [...stages, bedtime, wakeTime];

  static const all = [hours, ...detail, manual];
}
