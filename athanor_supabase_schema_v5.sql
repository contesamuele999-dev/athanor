-- =============================================================================
-- ATHANOR — Schema v5 (incrementale)
-- Aggiunge il ruolo CONDUTTORE: sotto l'admin, assegna esercizi solo alle
-- persone del suo gruppo. Ogni viandante ha al massimo un conduttore.
-- Esegui DOPO athanor_supabase_schema_v4.sql. È idempotente.
-- Ruoli possibili in profiles.role: 'admin' | 'conduttore' | 'viandante'.
-- =============================================================================

-- 1. Il conduttore di ogni persona
alter table public.profiles
  add column if not exists conductor_id uuid references public.profiles(id) on delete set null;
create index if not exists profiles_conductor_idx on public.profiles(conductor_id);

-- 2. Funzioni d'aiuto (security definer: leggono profiles senza ricadere nella RLS)
create or replace function public.is_conductor()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'conduttore');
$$;
create or replace function public.my_conductor()
returns uuid language sql stable security definer set search_path = public as $$
  select conductor_id from public.profiles where id = auth.uid();
$$;
create or replace function public.role_of(uid uuid)
returns text language sql stable security definer set search_path = public as $$
  select role from public.profiles where id = uid;
$$;
create or replace function public.conductor_of(uid uuid)
returns uuid language sql stable security definer set search_path = public as $$
  select conductor_id from public.profiles where id = uid;
$$;
revoke execute on function public.is_conductor(), public.my_conductor(),
  public.role_of(uuid), public.conductor_of(uuid) from public, anon;
grant execute on function public.is_conductor(), public.my_conductor(),
  public.role_of(uuid), public.conductor_of(uuid) to authenticated;

-- 3. PROFILI: il conduttore vede il suo gruppo; l'admin nomina ruoli e conduttori
drop policy if exists "profiles_select_conductor" on public.profiles;
create policy "profiles_select_conductor" on public.profiles
  for select using (conductor_id = auth.uid() and public.is_conductor());
drop policy if exists "profiles_update_admin" on public.profiles;
create policy "profiles_update_admin" on public.profiles
  for update using (public.is_admin()) with check (public.is_admin());

-- ruolo e conduttore cambiano solo da un admin (o dall'SQL Editor)
create or replace function public.protect_role()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if tg_op = 'INSERT' then
      new.role := 'viandante'; new.conductor_id := null;
    else
      new.role := old.role; new.conductor_id := old.conductor_id;
    end if;
  end if;
  return new;
end; $$;

-- 4. ESERCIZI ASSEGNATI
-- "Per tutti" (user_id null) vale per tutti se lo crea l'admin,
-- solo per il gruppo se lo crea un conduttore.
drop policy if exists "assigned_read_own" on public.assigned_exercises;
create policy "assigned_read_own" on public.assigned_exercises
  for select using (
    user_id = auth.uid() or created_by = auth.uid() or public.is_admin()
    or (user_id is null and (created_by is null
        or created_by = public.my_conductor()
        or public.role_of(created_by) = 'admin'))
  );
-- il conduttore gestisce solo i propri esercizi, assegnati a sé o al suo gruppo
drop policy if exists "assigned_write_conductor" on public.assigned_exercises;
create policy "assigned_write_conductor" on public.assigned_exercises
  for all using (public.is_conductor() and created_by = auth.uid())
  with check (
    public.is_conductor() and created_by = auth.uid()
    and (user_id is null or user_id = auth.uid() or public.conductor_of(user_id) = auth.uid())
  );

-- il conduttore vede quanto vengono svolti i suoi esercizi
drop policy if exists "assigned_logs_read_conductor" on public.assigned_logs;
create policy "assigned_logs_read_conductor" on public.assigned_logs
  for select using (
    exists (select 1 from public.assigned_exercises e where e.id = exercise_id and e.created_by = auth.uid())
  );

notify pgrst, 'reload schema';

-- =============================================================================
-- Nomine: dall'app (schermata Tu > Persone, solo admin) oppure qui:
--   update public.profiles set role = 'conduttore' where id = '<id>';
--   update public.profiles set conductor_id = '<id conduttore>' where id = '<id viandante>';
-- =============================================================================
