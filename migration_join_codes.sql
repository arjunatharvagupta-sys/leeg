-- ============================================================================
-- League join codes + self-join — migration for an EXISTING database.
-- Paste this into the Supabase SQL Editor and run it (idempotent — safe to
-- re-run). For a fresh database, schema.sql already includes everything here.
--
-- What this adds:
--   1. leagues.join_code  — an 8-character code, unique per league, generated
--      automatically for every league (including existing rows).
--   2. join_league(code, display_name) — RPC a signed-in player calls to join
--      the league that owns the code. SECURITY DEFINER bypasses RLS, but it
--      only ever inserts the caller into the league whose code matched, so
--      players can't add themselves to an arbitrary league.
--   3. regenerate_join_code(league_id) — owner-only RPC to replace the code.
-- ============================================================================

-- 1) Give every league a unique join code (default covers future inserts)
alter table public.leagues
  add column if not exists join_code text
  default upper(substr(md5(random()::text), 1, 8));

update public.leagues
set join_code = upper(substr(md5(random()::text), 1, 8))
where join_code is null or join_code = '';

alter table public.leagues alter column join_code set not null;

create unique index if not exists leagues_join_code_idx
  on public.leagues (join_code);

-- 2) Self-join RPC
create or replace function public.join_league(code text, display_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_league_id uuid;
  v_uid       uuid := auth.uid();
  v_name      text;
begin
  if v_uid is null then
    raise exception 'You must be signed in to join a league.';
  end if;

  select l.id into v_league_id
  from public.leagues l
  where l.join_code = upper(btrim(code)) and l.is_active;

  if v_league_id is null then
    raise exception 'That join code is invalid.';
  end if;

  v_name := nullif(btrim(display_name), '');
  if v_name is null then
    select p.display_name into v_name from public.profiles p where p.id = v_uid;
  end if;
  v_name := coalesce(v_name, 'Player');

  if exists (
    select 1 from public.players p
    where p.league_id = v_league_id and p.profile_id = v_uid
  ) then
    update public.players set name = v_name
    where league_id = v_league_id and profile_id = v_uid;
  else
    insert into public.players (league_id, profile_id, name)
    values (v_league_id, v_uid, v_name);
  end if;

  return v_league_id;
end;
$$;

-- 3) Owner-only code regeneration
create or replace function public.regenerate_join_code(p_league_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_code text;
begin
  if not public.is_league_owner(p_league_id) then
    raise exception 'Only the league owner can change the join code.';
  end if;

  loop
    v_code := upper(substr(md5(random()::text), 1, 8));
    exit when not exists (select 1 from public.leagues where join_code = v_code);
  end loop;

  update public.leagues set join_code = v_code where id = p_league_id;
  return v_code;
end;
$$;

-- 4) Only signed-in users may call these (default privileges would allow anon)
revoke execute on function public.join_league(text, text) from anon, public;
revoke execute on function public.regenerate_join_code(uuid) from anon, public;
grant execute on function public.join_league(text, text) to authenticated;
grant execute on function public.regenerate_join_code(uuid) to authenticated;
