/// What a scanned exercise name becomes if the user saves the draft.
///
/// Pure Dart: no Flutter, no Drift.
library;

class ScanMatch {
  /// The catalog exercise the name matches, or null when saving would create
  /// a new custom exercise under the name as written.
  final String? existingName;

  /// Close names to offer in place of creating a new exercise.
  final List<String> suggestions;

  const ScanMatch.existing(String name)
    : existingName = name,
      suggestions = const [];
  const ScanMatch.created({this.suggestions = const []}) : existingName = null;

  bool get isNew => existingName == null;
}
