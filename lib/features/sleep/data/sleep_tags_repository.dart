import 'dart:async';

import 'package:herculex/features/sleep/domain/sleep_tag.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The evening tags of each night, kept on this device only. A night's tags
/// describe the evening before it and are filed under the night's `dateIso`.
///
/// The keys are not in `SyncedPreferenceKeys`, so they never sync, and they are
/// not device-scoped, so they leave the phone with the account they belong to.
class SleepTagsRepository {
  SleepTagsRepository(this._prefs);

  static const keyPrefix = 'sleep_tags_v1_';

  final SharedPreferences _prefs;
  final _changes = StreamController<void>.broadcast();

  /// Fires after every write made through this repository.
  Stream<void> get changes => _changes.stream;

  Set<SleepTag> tagsFor(String dateIso) {
    final ids = _prefs.getString('$keyPrefix$dateIso')?.split(',') ?? const [];
    // An id this build does not know (written by a newer one) is skipped.
    return {
      for (final tag in SleepTag.values)
        if (ids.contains(tag.id)) tag,
    };
  }

  /// Replaces the night's tags; an empty set removes them.
  Future<void> setTags(String dateIso, Set<SleepTag> tags) async {
    if (tags.isEmpty) return deleteFor(dateIso);
    await _prefs.setString(
      '$keyPrefix$dateIso',
      SleepTag.values.where(tags.contains).map((tag) => tag.id).join(','),
    );
    _notify();
  }

  /// The tagged nights on or after [fromIso], by their `dateIso`.
  Map<String, Set<SleepTag>> allSince(String fromIso) {
    final byNight = <String, Set<SleepTag>>{};
    for (final key in _prefs.getKeys()) {
      if (!key.startsWith(keyPrefix)) continue;
      final dateIso = key.substring(keyPrefix.length);
      if (dateIso.compareTo(fromIso) < 0) continue;
      final tags = tagsFor(dateIso);
      if (tags.isNotEmpty) byNight[dateIso] = tags;
    }
    return byNight;
  }

  Future<void> deleteFor(String dateIso) async {
    await _prefs.remove('$keyPrefix$dateIso');
    _notify();
  }

  void dispose() => _changes.close();

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }
}
