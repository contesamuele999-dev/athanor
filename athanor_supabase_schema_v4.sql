-- =============================================================================
-- ATHANOR — Schema v4 (incrementale)
-- Frequenza "all'occorrenza": times_per_day = 0 (nessun obiettivo giornaliero).
-- Esegui DOPO athanor_supabase_schema_v3.sql. Idempotente.
-- =============================================================================
alter table public.assigned_exercises drop constraint if exists assigned_exercises_times_per_day_check;
alter table public.assigned_exercises add constraint assigned_exercises_times_per_day_check check (times_per_day between 0 and 20);
alter table public.habit_exercises drop constraint if exists habit_exercises_times_per_day_check;
alter table public.habit_exercises add constraint habit_exercises_times_per_day_check check (times_per_day between 0 and 20);
