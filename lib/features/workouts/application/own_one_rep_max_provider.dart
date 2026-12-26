import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/own_one_rep_max.dart';

class OwnOneRepMaxNotifier extends Notifier<OwnOneRepMaxes> {
  @override
  OwnOneRepMaxes build() =>
      OwnOneRepMaxes.read(ref.watch(sharedPreferencesProvider));

  Future<void> set(ExerciseCatalogData exercise, double? kg) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await OwnOneRepMaxes.save(prefs, exercise, kg);
    state = OwnOneRepMaxes.read(prefs);
  }
}

final ownOneRepMaxesProvider =
    NotifierProvider<OwnOneRepMaxNotifier, OwnOneRepMaxes>(
      OwnOneRepMaxNotifier.new,
    );
