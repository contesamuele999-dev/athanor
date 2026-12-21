-- =============================================================================
-- ATHANOR — Schema v3 (incrementale)
-- Aggiunge: ripetizioni giornaliere degli esercizi, spunte sugli esercizi
-- assegnati, annotazione rapida dei condizionamenti (caduto / visto / superato).
-- Esegui DOPO athanor_supabase_schema.sql e athanor_supabase_schema_v2.sql.
-- È idempotente: puoi rieseguirlo senza danni.
-- =============================================================================

-- 1. ESERCIZI: quante volte al giorno
alter table public.assigned_exercises
  add column if not exists times_per_day int not null default 1 check (times_per_day between 1 and 20);
alter table public.habit_exercises
  add column if not exists times_per_day int not null default 1 check (times_per_day between 1 and 20);

-- 2. SPUNTE delle pratiche personali: da sì/no a conteggio
alter table public.habit_logs
  add column if not exists count int not null default 1 check (count >= 0);
update public.habit_logs set count = 0 where not done and count <> 0;

-- 3. SPUNTE degli esercizi assegnati (una riga per persona, esercizio e giorno)
create table if not exists public.assigned_logs (
  id          uuid primary key default gen_random_uuid(),
  exercise_id uuid not null references public.assigned_exercises(id) on delete cascade,
  user_id     uuid not null references auth.users(id) on delete cascade,
  log_date    date not null default current_date,
  count       int  not null default 1 check (count >= 0),
  unique (exercise_id, user_id, log_date)
);
create index if not exists assigned_logs_user_idx on public.assigned_logs(user_id, log_date);
alter table public.assigned_logs enable row level security;

drop policy if exists "assigned_logs_all_own" on public.assigned_logs;
create policy "assigned_logs_all_own" on public.assigned_logs
  for all using (auth.uid() = user_id)
  with check (
    auth.uid() = user_id
    -- la subquery passa dalla RLS: solo esercizi che l'utente può vedere
    and exists (select 1 from public.assigned_exercises e where e.id = exercise_id)
  );
-- l'admin vede quanto vengono svolti gli esercizi assegnati
drop policy if exists "assigned_logs_read_admin" on public.assigned_logs;
create policy "assigned_logs_read_admin" on public.assigned_logs
  for select using (public.is_admin());

-- 4. DIARIO: annotazione con un tocco (il resto si completa dopo, se serve)
alter table public.entries
  add column if not exists outcome text check (outcome in ('caduto','visto','superato'));
alter table public.entries alter column event set default '';
alter table public.entries alter column emotion drop not null;
alter table public.entries alter column intensity drop not null;

-- 5. SICUREZZA: prima chiunque poteva promuoversi admin aggiornando il proprio
--    profilo. Ora il ruolo cambia solo da un admin o dall'SQL Editor.
create or replace function public.protect_role()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if tg_op = 'INSERT' then new.role := 'viandante'; else new.role := old.role; end if;
  end if;
  return new;
end; $$;
drop trigger if exists protect_role on public.profiles;
create trigger protect_role before insert or update on public.profiles
  for each row execute function public.protect_role();

-- 6. PERMESSI: i progetti Supabase recenti non li danno da soli alle tabelle nuove.
--    Solo utenti con account; quali righe vedono lo decide la Row Level Security.
grant usage on schema public to authenticated;
grant select, insert, update, delete on
  public.profiles, public.blocks, public.entries, public.meetings,
  public.assigned_exercises, public.assigned_logs,
  public.habit_exercises, public.habit_logs to authenticated;
grant execute on function public.is_admin() to authenticated;
-- la view rispetta la RLS di chi la legge, invece di mostrare i dati di tutti
alter view public.opera_progress set (security_invoker = true);
grant select on public.opera_progress to authenticated;
-- fa rileggere subito lo schema all'API di Supabase
notify pgrst, 'reload schema';
