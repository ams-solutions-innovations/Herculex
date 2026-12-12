import 'dart:io';

import 'package:herculex/data/local/local_data_wipe.dart'
    show physiquePhotoFolderName;
import 'package:herculex/data/sync/ownership/local_data_ownership.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The half of a move that is outside the database: ids kept in preferences,
/// and the physique photo folders named after a goal's id.
///
/// Safe to run twice: an id that has already moved is not found again.
class LocalReferenceRewriter {
  LocalReferenceRewriter({
    required SharedPreferences preferences,
    Future<Directory?> Function()? documentsDirectory,
  }) : _preferences = preferences,
       _documentsDirectory = documentsDirectory ?? _appDocuments;

  final SharedPreferences _preferences;
  final Future<Directory?> Function() _documentsDirectory;

  static Future<Directory?> _appDocuments() async {
    try {
      return await getApplicationDocumentsDirectory();
    } on Exception {
      return null;
    }
  }

  Future<void> rewrite(Map<String, String> movedIds) async {
    await _renamePhotoFolders(movedIds);
    await _rewritePreferences(movedIds);
  }

  Future<void> _renamePhotoFolders(Map<String, String> movedIds) async {
    final documents = await _documentsDirectory();
    if (documents == null) return;
    final root = Directory(p.join(documents.path, physiquePhotoFolderName));
    if (!await root.exists()) return;
    // Listed first: renaming while listing can visit a folder twice.
    final folders = await root.list().toList();
    for (final folder in folders.whereType<Directory>()) {
      final next = movedIds[p.basename(folder.path)];
      if (next == null) continue;
      await folder.rename(p.join(root.path, next));
    }
  }

  Future<void> _rewritePreferences(Map<String, String> movedIds) async {
    final preferences = _preferences;
    await preferences.reload();
    for (final key in preferences.getKeys().toList()) {
      final value = preferences.get(key);
      if (value is String) {
        final next = rewriteMovedIds(value, movedIds);
        if (next != value) await preferences.setString(key, next);
      } else if (value is List) {
        final list = preferences.getStringList(key) ?? const [];
        final next = [for (final v in list) rewriteMovedIds(v, movedIds)];
        if ([
          for (var i = 0; i < list.length; i++) list[i] != next[i],
        ].contains(true)) {
          await preferences.setStringList(key, next);
        }
      }
    }
  }
}
