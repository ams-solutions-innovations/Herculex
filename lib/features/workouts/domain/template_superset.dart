/// One template exercise as the superset planner sees it.
typedef TemplateRow = ({int id, int? group});

/// A superset links 2–5 exercises (same cap as the active workout).
const maxSupersetMembers = 5;

int _nextGroup(List<TemplateRow> rows) =>
    rows.fold<int>(0, (m, r) => (r.group ?? 0) > m ? r.group! : m) + 1;

/// Groups that change when exercise [id] is linked with the one below it.
/// [rows] are in template order. Empty when there is nothing to do: no next
/// exercise, they already share a group, the next one is in another superset,
/// or the group would pass [maxSupersetMembers].
Map<int, int?> linkWithNext(List<TemplateRow> rows, int id) {
  final i = rows.indexWhere((r) => r.id == id);
  if (i < 0 || i + 1 >= rows.length) return const {};
  final current = rows[i];
  final next = rows[i + 1];
  if (next.group != null) return const {};
  final group = current.group ?? _nextGroup(rows);
  final members = rows.where((r) => r.group == group).length;
  if (members + (current.group == null ? 2 : 1) > maxSupersetMembers) {
    return const {};
  }
  return {current.id: group, next.id: group};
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
