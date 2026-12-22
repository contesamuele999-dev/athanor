-- =============================================================================
-- ATHANOR — Schema v6 (incrementale)
-- Modalità facilitata: notifiche a orari casuali che propongono un esercizio.
-- Esegui DOPO athanor_supabase_schema_v5.sql. È idempotente.
-- Poi pubblica la funzione supabase/functions/promemoria (vedi README).
-- =============================================================================
create extension if not exists pg_cron;
create extension if not exists pg_net;

-- 1. IMPOSTAZIONI: una riga per persona
create table if not exists public.reminders (
  user_id   uuid primary key references auth.users(id) on delete cascade,
  active    boolean not null default false,
  per_day   int  not null default 3 check (per_day between 1 and 20),   -- media, non numero fisso
  from_time time not null default '09:00',
  to_time   time not null default '21:00',
  tz        text not null default 'Europe/Rome',
  next_at   timestamptz,
  constraint reminders_window check (to_time - from_time >= interval '1 hour')
);
create index if not exists reminders_next_idx on public.reminders(next_at) where active;

-- 2. DISPOSITIVI che ricevono le notifiche
create table if not exists public.push_subscriptions (
  endpoint text primary key check (endpoint like 'https://%'),
  user_id  uuid not null references auth.users(id) on delete cascade,
  p256dh   text not null,
  auth     text not null
);
create index if not exists push_subscriptions_user_idx on public.push_subscriptions(user_id);

-- 3. CHIAVI: le crea la funzione al primo avvio; nessun utente può leggerle
create table if not exists public.push_config (
  id          boolean primary key default true check (id),
  cron_secret text not null default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
  public_key  text,
  private_key text
);
insert into public.push_config default values on conflict do nothing;

alter table public.reminders          enable row level security;
alter table public.push_subscriptions enable row level security;
alter table public.push_config        enable row level security;   -- nessuna policy: chiusa a tutti

drop policy if exists "reminders_all_own" on public.reminders;
create policy "reminders_all_own" on public.reminders
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
drop policy if exists "push_subscriptions_all_own" on public.push_subscriptions;
create policy "push_subscriptions_all_own" on public.push_subscriptions
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- la sola chiave pubblica, che serve al browser per iscriversi
create or replace function public.push_key()
returns text language sql stable security definer set search_path = public as $$
  select public_key from public.push_config;
$$;

-- 4. PROSSIMO ORARIO: intervallo casuale tra 0,5 e 1,5 volte (fascia / media),
--    contando solo il tempo dentro la fascia. Così la media torna e le notifiche non si accavallano.
create or replace function public.next_reminder(since timestamptz, zone text, t0 time, t1 time, n int)
returns timestamptz language plpgsql volatile set search_path = public as $$
declare
  loc timestamp := since at time zone zone;
  d date := loc::date;
begin
  if loc::time < t0 then loc := d + t0;
  elsif loc::time >= t1 then d := d + 1; loc := d + t0;
  end if;
  loc := loc + (t1 - t0) / n * (0.5 + random());
  while loc >= d + t1 loop            -- quel che avanza passa al giorno dopo
    loc := (d + 1 + t0) + (loc - (d + t1));
    d := d + 1;
  end loop;
  return loc at time zone zone;
end; $$;

create or replace function public.reminders_plan()
returns trigger language plpgsql set search_path = public as $$
begin
  -- un fuso orario inesistente dà errore qui, non durante l'invio per tutti
  new.next_at := public.next_reminder(now(), new.tz, new.from_time, new.to_time, new.per_day);
  return new;
end; $$;
drop trigger if exists reminders_plan on public.reminders;
create trigger reminders_plan before insert or update of active, per_day, from_time, to_time, tz
  on public.reminders for each row execute function public.reminders_plan();

-- 5. COSA INVIARE ORA: fissa il prossimo orario e sceglie un esercizio ancora da fare
create or replace function public.due_reminders()
returns table (endpoint text, p256dh text, auth text, title text, body text)
language sql volatile security definer set search_path = public as $$
  with due as (
    update public.reminders r
       set next_at = public.next_reminder(now(), r.tz, r.from_time, r.to_time, r.per_day)
     where r.active and r.next_at <= now()
    returning r.user_id, (now() at time zone r.tz)::date as today,
              (now() at time zone r.tz)::time between r.from_time and r.to_time as inside
  )
  select s.endpoint, s.p256dh, s.auth, left(x.title, 120), left(coalesce(x.body, ''), 300)
  from due d
  cross join lateral (
    select * from (
      select h.title, h.note as body
      from public.habit_exercises h
      left join public.habit_logs l on l.habit_id = h.id and l.log_date = d.today
      where h.user_id = d.user_id and h.active
        and (h.times_per_day = 0 or coalesce(l.count, 0) < h.times_per_day)
      union all
      select a.title, a.description
      from public.assigned_exercises a
      left join public.assigned_logs l on l.exercise_id = a.id and l.user_id = d.user_id and l.log_date = d.today
      where (a.due_date is null or a.due_date >= d.today)
        and (a.times_per_day = 0 or coalesce(l.count, 0) < a.times_per_day)
        -- stessa visibilità della policy "assigned_read_own" (v5)
        and (a.user_id = d.user_id or (a.user_id is null and (
              a.created_by is null or a.created_by = d.user_id
              or a.created_by = public.conductor_of(d.user_id)
              or public.role_of(a.created_by) = 'admin'
              or public.role_of(d.user_id) = 'admin')))
    ) c order by random() limit 1
  ) x
  join public.push_subscriptions s on s.user_id = d.user_id
  where d.inside;
$$;

-- 6. PERMESSI
revoke all on public.push_config from anon, authenticated;
revoke all on public.reminders, public.push_subscriptions from anon;
grant select, insert, update, delete on public.reminders, public.push_subscriptions to authenticated;
grant select, update on public.push_config to service_role;
grant select, delete on public.push_subscriptions to service_role;
revoke execute on function public.push_key(), public.due_reminders() from public, anon, authenticated;
grant execute on function public.push_key() to authenticated;
grant execute on function public.due_reminders() to service_role;

-- 7. OGNI 5 MINUTI: chiama la funzione solo se c'è qualcosa da inviare (o le chiavi da creare)
select cron.schedule('athanor-promemoria', '*/5 * * * *', $cron$
  select net.http_post(
    url     := 'https://rghyyaganebjifhicfed.supabase.co/functions/v1/promemoria',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-cron-secret', c.cron_secret),
    body    := '{}'::jsonb)
  from public.push_config c
  where c.public_key is null
     or exists (select 1 from public.reminders where active and next_at <= now());
$cron$);

-- 8. CONTROLLO: 3000 orari simulati restano nella fascia e rispettano la media di 3 al giorno
do $$
declare t timestamptz := '2026-01-01 12:00+01'; t_start timestamptz := t; l time; media numeric;
begin
  for i in 1..3000 loop
    t := public.next_reminder(t, 'Europe/Rome', '09:00', '21:00', 3);
    l := (t at time zone 'Europe/Rome')::time;
    assert l >= '09:00' and l < '21:00', 'orario fuori fascia: ' || l;
  end loop;
  media := 3000 / (extract(epoch from t - t_start) / 86400);
  assert media between 2.8 and 3.2, 'media sbagliata: ' || media;
end $$;

notify pgrst, 'reload schema';
