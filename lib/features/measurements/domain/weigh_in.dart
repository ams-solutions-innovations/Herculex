/// The pose a weigh-in's scale photo is filed under in the progress photos.
/// It shows the scale's display, not the body, so every list of body photos
/// leaves it out.
const weighInScalePose = 'scale';

/// What a weigh-in sheet hands back: the weight and when it was taken, plus
/// the optional photos. Pure Dart; the photo paths are image-picker temp files.
class WeighInInput {
  const WeighInInput({
    required this.kg,
    required this.measuredAt,
    this.scalePhotoPath,
    this.bodyPhotoPath,
    this.bodyPose = 'front',
  });

  final double kg;
  final DateTime measuredAt;
  final String? scalePhotoPath;
  final String? bodyPhotoPath;
  final String bodyPose;
}

/// What saving a weigh-in could not do. The weigh-in itself is always kept.
class WeighInSaveResult {
  const WeighInSaveResult({this.photosFailed = 0});

  final int photosFailed;
}

/// Today at [hour]:[minute], or yesterday when that is later than [now]: a
/// weigh-in cannot be in the future, and one picked at 23:50 just after
/// midnight was last night's.
DateTime resolveWeighInTime({
  required DateTime now,
  required int hour,
  required int minute,
}) {
  final today = DateTime(now.year, now.month, now.day, hour, minute);
  return today.isAfter(now)
      ? DateTime(now.year, now.month, now.day - 1, hour, minute)
      : today;
}

/// [day] at [hour]:[minute], never later than [now]: a weigh-in cannot be in
/// the future, so today's time that has not come yet becomes this minute.
DateTime weighInOnDay({
  required DateTime now,
  required DateTime day,
  required int hour,
  required int minute,
}) {
  final at = DateTime(day.year, day.month, day.day, hour, minute);
  return at.isAfter(now)
      ? DateTime(now.year, now.month, now.day, now.hour, now.minute)
      : at;
}
