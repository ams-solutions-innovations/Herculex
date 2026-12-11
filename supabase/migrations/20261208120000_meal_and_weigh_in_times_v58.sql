-- Schema v58: an optional eating time on food entries and a time on weigh-ins.
-- Both are nullable: null means "not said", never a guess from logged_at.
alter table public.food_entries add column if not exists eaten_at timestamptz;
alter table public.body_measurements add column if not exists measured_at timestamptz;
