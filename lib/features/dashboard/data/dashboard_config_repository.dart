import 'dart:async';

import 'package:herculex/features/dashboard/domain/dashboard_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the editable dashboard layout (V2 §18) in SharedPreferences as a
/// single compact string under [_key].
class DashboardConfigRepository {
  static const _key = 'dashboard_config_v1';
  static const _shapeKey = 'dashboard_card_shape_v1';

  /// Set once Labs has been turned on in a layout that had it hidden. The
  /// layout is not synced, so neither is this.
  static const _labsPromotedKey = 'dashboard_labs_promoted_v1';
  final SharedPreferences _prefs;

  DashboardConfigRepository(this._prefs);

  /// [calm] is the Sage look: with nothing usable saved it starts from
  /// [DashboardConfig.calmDefaults]. A saved layout is returned as it is.
  DashboardConfig load({bool calm = false}) {
    final stored = _prefs.getString(_key);
    final config = DashboardConfig.decode(
      stored,
      fallback: calm ? DashboardConfig.calmDefaults : DashboardConfig.defaults,
    );
    if (_prefs.getBool(_labsPromotedKey) ?? false) return config;
    // Both writes reach the in-memory cache before the next read.
    unawaited(_prefs.setBool(_labsPromotedKey, true));
    if (stored == null) return config;
    final promoted = config.promoteHiddenLabs();
    unawaited(save(promoted));
    return promoted;
  }

  Future<void> save(DashboardConfig config) async {
    await _prefs.setString(_key, config.encode());
  }

  DashboardCardShape loadShape() =>
      DashboardCardShape.fromId(_prefs.getString(_shapeKey));

  Future<void> saveShape(DashboardCardShape shape) async {
    await _prefs.setString(_shapeKey, shape.id);
  }
}
