import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';

/// `dateIso` → stored path of that day's scale photo.
final scalePhotoPathsProvider = StreamProvider<Map<String, String>>((ref) {
  return ref.watch(measurementsRepositoryProvider).watchScalePhotoPaths();
});
