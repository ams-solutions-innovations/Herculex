// The order of the cards on the Sleep page and which are hidden. Pure Dart,
// stored the way the dashboard stores its own layout.

/// The parts of the page in the card editor. A card stays in its group.
enum SleepCardGroup {
  lastNight('Last night'),
  tonight('Tonight'),
  body('Your body'),
  week('Week'),
  affects('What affects you');

  const SleepCardGroup(this.label);

  final String label;
}

/// Every card that can be moved or hidden, in its default order. Renaming a
/// value loses the user's choice for it.
enum SleepCard {
  summary(SleepCardGroup.lastNight, 'Ring and verdict'),
  today(SleepCardGroup.lastNight, 'What it means today'),
  timeline(SleepCardGroup.lastNight, 'Hour by hour'),
  stages(SleepCardGroup.lastNight, 'Stages'),
  tonight(SleepCardGroup.tonight, 'Sleep outlook'),
  hrv(SleepCardGroup.body, 'HRV'),
  heartRate(SleepCardGroup.body, 'Heart rate'),
  vitals(SleepCardGroup.body, 'Breathing and blood oxygen'),
  hrvTrend(SleepCardGroup.body, 'HRV over 30 nights'),
  training(SleepCardGroup.body, "Today's training"),
  average(SleepCardGroup.week, 'Weekly average'),
  bedtimes(SleepCardGroup.week, 'When you slept'),
  regularity(SleepCardGroup.week, 'Regularity'),
  debt(SleepCardGroup.week, "Sleep you're missing"),
  nights(SleepCardGroup.week, 'Night by night'),
  trend(SleepCardGroup.week, 'Long-term trend'),
  wakeTimes(SleepCardGroup.week, 'Usual wake-up'),
  patterns(SleepCardGroup.affects, 'Compared nights'),
  standout(SleepCardGroup.affects, 'What stood out'),
  lifting(SleepCardGroup.affects, 'Sleep and lifting'),
  tags(SleepCardGroup.affects, 'Evening tags'),
  coach(SleepCardGroup.affects, 'Ask the coach');

  const SleepCard(this.group, this.label);

  final SleepCardGroup group;
  final String label;
}

typedef SleepCardSlot = ({SleepCard card, bool visible});

class SleepCardLayout {
  const SleepCardLayout(this.slots);

  static final SleepCardLayout defaults = SleepCardLayout([
    for (final card in SleepCard.values) (card: card, visible: true),
  ]);

  /// Every card once.
  final List<SleepCardSlot> slots;

  List<SleepCardSlot> slotsOf(SleepCardGroup group) => [
    for (final s in slots)
      if (s.card.group == group) s,
  ];

  /// The group's cards to draw, in the user's order.
  List<SleepCard> visibleIn(SleepCardGroup group) => [
    for (final s in slotsOf(group))
      if (s.visible) s.card,
  ];

  /// Moves a card within its group; both indexes count that group's cards.
  SleepCardLayout reorder(SleepCardGroup group, int oldIndex, int newIndex) {
    final moved = slotsOf(group);
    if (oldIndex < 0 || oldIndex >= moved.length) return this;
    final slot = moved.removeAt(oldIndex);
    moved.insert(newIndex.clamp(0, moved.length), slot);
    var next = 0;
    return SleepCardLayout([
      for (final s in slots) s.card.group == group ? moved[next++] : s,
    ]);
  }

  SleepCardLayout toggle(SleepCard card) => SleepCardLayout([
    for (final s in slots)
      s.card == card ? (card: s.card, visible: !s.visible) : s,
  ]);

  String encode() =>
      slots.map((s) => '${s.card.name}:${s.visible ? 1 : 0}').join(',');

  /// Unknown names are dropped, and cards the stored value does not know are
  /// added at the end, so an update never loses one.
  static SleepCardLayout decode(String? raw) {
    if (raw == null || raw.isEmpty) return defaults;
    final byName = SleepCard.values.asNameMap();
    final slots = <SleepCardSlot>[];
    final seen = <SleepCard>{};
    for (final entry in raw.split(',')) {
      final parts = entry.split(':');
      final card = byName[parts.first];
      if (card == null || !seen.add(card)) continue;
      slots.add((card: card, visible: parts.length < 2 || parts[1] != '0'));
    }
    return SleepCardLayout([
      ...slots,
      for (final card in SleepCard.values)
        if (!seen.contains(card)) (card: card, visible: true),
    ]);
  }
}
