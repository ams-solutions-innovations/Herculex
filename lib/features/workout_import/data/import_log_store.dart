import 'dart:convert';

import 'package:herculex/features/workout_import/domain/import_log_entry.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The import logbook, kept on this device.
///
/// It lives in preferences rather than the database so the first version of
/// import needed no schema change. The sessions themselves sync as usual;
/// only this list of past imports is per device.
class ImportLogStore {
  static const _key = 'workout_import_log_v1';

  final SharedPreferences _prefs;

  ImportLogStore(this._prefs);

  /// Newest first.
  List<ImportLogEntry> entries() {
    final raw = _prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final entries = [
        for (final item in decoded) ?ImportLogEntry.fromJson(item),
      ]..sort((a, b) => b.importedAt.compareTo(a.importedAt));
      return List.unmodifiable(entries);
    } on FormatException {
      return const [];
    }
  }

  Future<void> add(ImportLogEntry entry) =>
      _write([entry, ...entries().where((e) => e.id != entry.id)]);

  Future<void> replace(ImportLogEntry entry) =>
      _write([for (final e in entries()) e.id == entry.id ? entry : e]);

  Future<void> _write(List<ImportLogEntry> entries) =>
      _prefs.setString(_key, jsonEncode([for (final e in entries) e.toJson()]));
}
