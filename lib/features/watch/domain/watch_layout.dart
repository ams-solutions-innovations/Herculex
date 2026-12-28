import 'package:flutter/foundation.dart';

/// One thing on the watch's Home, and whether it is shown.
@immutable
class WatchTile {
  const WatchTile(this.id, {required this.shown});

  final String id;
  final bool shown;

  Map<String, Object> toJson() => {'id': id, 'shown': shown};
}

/// What the watch shows and asks while training.
@immutable
class WatchSwitches {
  const WatchSwitches({
    this.heart = true,
    this.weightColours = true,
    this.autoRest = true,
    this.askKeep = true,
    this.rpe = true,
  });

  /// Anything that is not a plain yes or no reads as on.
  factory WatchSwitches.fromJson(Object? json) {
    final map = json is Map ? json : const <String, Object>{};
    bool read(String key) => map[key] != false;
    return WatchSwitches(
      heart: read('heart'),
      weightColours: read('weightColours'),
      autoRest: read('autoRest'),
      askKeep: read('askKeep'),
      rpe: read('rpe'),
    );
  }

  final bool heart;
  final bool weightColours;
  final bool autoRest;
  final bool askKeep;
  final bool rpe;

  Map<String, bool> toJson() => {
    'heart': heart,
    'weightColours': weightColours,
    'autoRest': autoRest,
    'askKeep': askKeep,
    'rpe': rpe,
  };

  WatchSwitches copyWith({
    bool? heart,
    bool? weightColours,
    bool? autoRest,
    bool? askKeep,
    bool? rpe,
  }) => WatchSwitches(
    heart: heart ?? this.heart,
    weightColours: weightColours ?? this.weightColours,
    autoRest: autoRest ?? this.autoRest,
    askKeep: askKeep ?? this.askKeep,
    rpe: rpe ?? this.rpe,
  );
}

/// How the member arranged the Apple Watch: what Home holds and in what order,
/// which colours it draws with and what it does while training. Either device
/// may change it; the newer edit wins.
@immutable
class WatchLayout {
  const WatchLayout({
    this.updatedAtEpochMs = 0,
    this.tiles = _standardTiles,
    this.colours = phoneColours,
    this.switches = const WatchSwitches(),
  });

  /// Whatever the input, the result is usable: known tiles once each, the
  /// missing ones at the end and hidden, and Workout always shown. A tile this
  /// version does not know is kept for the version that does.
  factory WatchLayout.fromJson(Map<String, dynamic> json) {
    final stamp = json['updatedAtEpochMs'];
    final colours = json['colours'];
    final rows = json['tiles'];
    final tiles = <String, bool>{};
    if (rows is List) {
      for (final row in rows.whereType<Map<dynamic, dynamic>>()) {
        final id = row['id'];
        if (id is String) {
          tiles.putIfAbsent(id, () => row['shown'] == true);
        }
      }
      for (final id in tileIds) {
        tiles.putIfAbsent(id, () => false);
      }
      tiles[workoutTile] = true;
    }
    return WatchLayout(
      updatedAtEpochMs: stamp is num ? stamp.toInt() : 0,
      tiles: rows is List
          ? [for (final e in tiles.entries) WatchTile(e.key, shown: e.value)]
          : _standardTiles,
      colours: colours is String ? colours : phoneColours,
      switches: WatchSwitches.fromJson(json['switches']),
    );
  }

  static const version = 1;

  /// The colour choice that follows the phone.
  static const phoneColours = 'phone';

  /// The big card. It can be moved, never hidden.
  static const workoutTile = 'workout';

  static const tileIds = [
    workoutTile,
    'food',
    'readiness',
    'water',
    'fasting',
    'heart',
  ];

  static const _standardTiles = [
    WatchTile(workoutTile, shown: true),
    WatchTile('food', shown: true),
    WatchTile('readiness', shown: true),
    WatchTile('water', shown: true),
    WatchTile('fasting', shown: false),
    WatchTile('heart', shown: false),
  ];

  static const standard = WatchLayout();

  /// When the member last changed it; 0 while it is the standard one.
  final int updatedAtEpochMs;
  final List<WatchTile> tiles;

  /// [phoneColours] or the name of a colour theme.
  final String colours;
  final WatchSwitches switches;

  Map<String, dynamic> toJson() => {
    'version': version,
    'updatedAtEpochMs': updatedAtEpochMs,
    'tiles': [for (final tile in tiles) tile.toJson()],
    'colours': colours,
    'switches': switches.toJson(),
  };

  /// The tiles this version can draw, in the member's order.
  List<WatchTile> get knownTiles => [
    for (final tile in tiles)
      if (tileIds.contains(tile.id)) tile,
  ];

  /// The small tiles Home has room for, in order.
  List<String> get smallShown => [
    for (final tile in knownTiles)
      if (tile.shown && tile.id != workoutTile) tile.id,
  ].take(3).toList();

  /// Whether the big card sits above the small tiles.
  bool get workoutLeads {
    for (final tile in knownTiles) {
      if (tile.shown) return tile.id == workoutTile;
    }
    return true;
  }

  /// Shows or hides a tile. Workout stays.
  WatchLayout withTileShown(String id, {required bool shown}) {
    if (id == workoutTile) return this;
    return copyWith(
      tiles: [
        for (final tile in tiles)
          tile.id == id ? WatchTile(id, shown: shown) : tile,
      ],
    );
  }

  /// [id] moved to [index] among [knownTiles]; unknown ones follow.
  WatchLayout withTileAt(String id, int index) {
    final known = knownTiles;
    final from = known.indexWhere((tile) => tile.id == id);
    if (from < 0) return this;
    final moved = known.removeAt(from);
    known.insert(index.clamp(0, known.length), moved);
    return copyWith(
      tiles: [
        ...known,
        for (final tile in tiles)
          if (!tileIds.contains(tile.id)) tile,
      ],
    );
  }

  /// [other] when it was changed after this one.
  WatchLayout newer(WatchLayout other) =>
      other.updatedAtEpochMs > updatedAtEpochMs ? other : this;

  WatchLayout copyWith({
    int? updatedAtEpochMs,
    List<WatchTile>? tiles,
    String? colours,
    WatchSwitches? switches,
  }) => WatchLayout(
    updatedAtEpochMs: updatedAtEpochMs ?? this.updatedAtEpochMs,
    tiles: tiles ?? this.tiles,
    colours: colours ?? this.colours,
    switches: switches ?? this.switches,
  );
}
