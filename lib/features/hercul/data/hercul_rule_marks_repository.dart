import 'dart:convert';

import 'package:herculex/features/hercul/domain/hercul_rule_check.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The founder's keep / fix / kill marks, kept on this phone only: they are
/// notes about the app's copy, not the user's data.
class HerculRuleMarksRepository {
  static const _key = 'hercul_rule_marks_v1';
  final SharedPreferences _prefs;

  HerculRuleMarksRepository(this._prefs);

  Map<String, RuleMark> load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return const {};
    final stored = jsonDecode(raw) as Map<String, dynamic>;
    return {
      for (final entry in stored.entries)
        entry.key: ?RuleMark.values.asNameMap()[entry.value],
    };
  }

  Future<void> save(Map<String, RuleMark> marks) async {
    await _prefs.setString(
      _key,
      jsonEncode({for (final e in marks.entries) e.key: e.value.name}),
    );
  }
}
