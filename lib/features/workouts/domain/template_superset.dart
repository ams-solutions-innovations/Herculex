/// One template exercise as the superset planner sees it.
typedef TemplateRow = ({int id, int? group});

/// A superset links two exercises or more, up to a long kettlebell circuit.
/// The active workout uses the same cap.
const maxSupersetMembers = 20;

int _nextGroup(List<TemplateRow> rows) =>
    rows.fold<int>(0, (m, r) => (r.group ?? 0) > m ? r.group! : m) + 1;

/// Groups that change when exercise [id] is linked with the one below it. If
/// either is in a superset already, the other joins it with all its partners.
/// [rows] are in template order. Empty when there is nothing to do: no next
/// exercise, they already share a group, or the group would pass
/// [maxSupersetMembers].
Map<int, int?> linkWithNext(List<TemplateRow> rows, int id) {
  final i = rows.indexWhere((r) => r.id == id);
  if (i < 0 || i + 1 >= rows.length) return const {};
  final current = rows[i];
  final next = rows[i + 1];
  if (current.group != null && current.group == next.group) return const {};
  final group = current.group ?? next.group ?? _nextGroup(rows);
  final joined = {?current.group, ?next.group};
  final members = [
    for (final r in rows)
      if (r.id == current.id || r.id == next.id || joined.contains(r.group)) r,
  ];
  if (members.length > maxSupersetMembers) return const {};
  return {
    for (final m in members)
      if (m.group != group) m.id: group,
  };
}

/// Groups that change when the link between [id] and the next member of its
/// superset is cut. The part after the cut gets its own group; a part left
/// with a single exercise is no superset at all.
Map<int, int?> splitAfter(List<TemplateRow> rows, int id) {
  final row = rows.where((r) => r.id == id).firstOrNull;
  final group = row?.group;
  if (group == null) return const {};
  final members = [
    for (final r in rows)
      if (r.group == group) r.id,
  ];
  final cut = members.indexOf(id) + 1;
  if (cut >= members.length) return const {};
  final head = members.sublist(0, cut);
  final tail = members.sublist(cut);
  final tailGroup = tail.length >= 2 ? _nextGroup(rows) : null;
  return {
    if (head.length < 2)
      for (final h in head) h: null,
    for (final t in tail) t: tailGroup,
  };
}
