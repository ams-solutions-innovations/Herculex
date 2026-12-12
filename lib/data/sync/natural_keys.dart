/// Tables where an account has one row per key other than its id: a day, a
/// week, a target's scope and start date. A second device, or data moved in
/// from another account, can have made its own row for the same key.
///
/// The cloud refuses the second id, so on pull the cloud's row takes the local
/// one over, id and all, instead of failing against the local unique index on
/// every sync from then on.
///
/// The values are the key columns, each with what an older cloud row that has
/// none stands for.
const syncNaturalKeys = <String, Map<String, String?>>{
  'nutrition_targets': {
    'applies_to': 'global',
    'effective_from_date_iso': '0001-01-01',
  },
  'daily_summaries': {'date_iso': null},
  'carb_cycle_plans': {'week_start_iso': null},
};
