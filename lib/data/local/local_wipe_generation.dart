/// How many local wipes this process has started. The wipe moves it on
/// before it deletes anything (see `wipeAllLocalUserData`).
///
/// Work that writes behind the UI, such as the health import's catch-ups,
/// reads [current] when a pass starts and calls [ensureUnchangedSince] inside
/// its write transaction. Drift runs one transaction at a time, so the pass
/// either commits before the wipe's transaction, which then deletes what it
/// wrote, or writes nothing: what was read for one account never lands in
/// the next one's database.
abstract final class LocalWipeGeneration {
  static int _current = 0;

  /// The generation now, to compare with later.
  static int get current => _current;

  /// Called first thing by a wipe.
  static void advance() => _current++;

  /// Whether a wipe has started since [generation] was read.
  static bool changedSince(int generation) => _current != generation;

  /// Throws [LocalDataWipedException] if a wipe has started since
  /// [generation] was read.
  static void ensureUnchangedSince(int generation) {
    if (changedSince(generation)) throw const LocalDataWipedException();
  }
}

/// A write given up because the local data was wiped after its pass began.
class LocalDataWipedException implements Exception {
  const LocalDataWipedException();

  @override
  String toString() =>
      'LocalDataWipedException: the local data was wiped during this pass';
}
