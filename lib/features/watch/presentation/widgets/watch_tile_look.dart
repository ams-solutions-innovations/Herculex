import 'package:flutter/material.dart';

/// How a Home tile is named and drawn, on the preview and in the list. The
/// tint is a key of the watch palette; Heart is red in every theme.
({String name, IconData icon, String? tint}) watchTileLook(
  String id,
) => switch (id) {
  'food' => (
    name: 'Calories',
    icon: Icons.local_fire_department_rounded,
    tint: 'food',
  ),
  'readiness' => (name: 'Readiness', icon: Icons.bolt_rounded, tint: 'ready'),
  'water' => (name: 'Water', icon: Icons.water_drop_rounded, tint: 'water'),
  'fasting' => (name: 'Fasting', icon: Icons.nightlight_round, tint: 'fast'),
  'heart' => (name: 'Heart', icon: Icons.favorite_rounded, tint: null),
  _ => (name: 'Workout', icon: Icons.play_arrow_rounded, tint: 'hero'),
};

/// A palette colour. The watch face is black in every theme of the phone.
Color watchColour(Map<String, int> palette, String? key) => key == null
    ? const Color(0xFFFF453A) // fixed-colour: heart red, as on the watch
    : Color(0xFF000000 | palette[key]!);
