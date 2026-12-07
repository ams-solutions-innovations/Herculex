-- Schema v55: add nullable emoji icon column for workouts, templates, and programs.
alter table public.workout_sessions add column if not exists icon text;
alter table public.programs add column if not exists icon text;
alter table public.program_days add column if not exists icon text;
alter table public.workout_templates add column if not exists icon text;
