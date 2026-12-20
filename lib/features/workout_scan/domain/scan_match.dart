/// What a scanned exercise name becomes if the user saves the draft.
///
/// Pure Dart: no Flutter, no Drift.
library;

class ScanMatch {
  /// The catalog exercise the name matches, or null when saving would create
  /// a new custom exercise under the name as written.
  final String? existingName;

  const ScanMatch.existing(String name) : existingName = name;
  const ScanMatch.created() : existingName = null;

  bool get isNew => existingName == null;
}
