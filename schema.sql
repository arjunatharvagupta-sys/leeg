-- ============================================================================
-- League Management Platform — MVP Schema
-- Target: Supabase (PostgreSQL 15+). Paste this file into the SQL Editor.
--
-- Design overview
-- --------------
--   profiles      -> one row per auth user (extends auth.users), created by trigger
--   leagues       -> a competition ("Sunday Tennis", "Downtown Soccer"); sport is
--                    free-form text so the same schema serves any sport
--   seasons       -> a league's periods of play (e.g. "Spring 2026")
--   players       -> league roster entries; a user joins the league themselves with a
--                    join code (join_league) — the league manager never adds names
--   teams         -> optional; team-sport leagues create these, 1v1 leagues never do
--   matches       -> scheduled/played games, belong to a season
--   match_sides   -> the two contestants of a match; each side is a player OR a team
--                    (CHECK enforces exactly one). This is what keeps the schema
--                    extensible across sports without a rewrite.
--   match_results -> 1:1 result per match (scores + winner, draw = NULL winner)
--   standings     -> view that computes points/rank per season from results and the
--                    league's scoring rules (points_for_win/draw/loss)
--   brackets      -> single-elimination playoff brackets for a season; the app
--                    seeds them from standings. Their matches live in
--                    bracket_matches (NOT matches), so playoffs never touch
--                    the regular season standings.
--   bracket_matches -> one knockout match per slot; each side is a seeded
--                    contestant (first round), the winner of an earlier
--                    bracket match (advancing), or a bye (auto-advance).
--
-- Cross-table integrity (the important part)
-- ------------------------------------------
--   * match_sides.league_id + composite foreign keys guarantee that a match's
--     contestants belong to the SAME league as the match:
--       match_sides (league_id, match_id) -> matches (league_id, id)
--       match_sides (league_id, team_id)  -> teams   (league_id, id)
--       match_sides (league_id, player_id)-> players (league_id, id)
--   * matches (league_id, season_id) -> seasons (league_id, id) guarantees a
--     match's denormalized league_id always equals its season's league.
--   league_id is deliberately denormalized onto matches and match_sides so RLS
--   and the hot queries stay simple — but the composite FKs keep it honest.
--
-- Scoring / ranking rules
-- -----------------------
--   leagues.scoring_rules (JSONB) currently understands:
--     points_for_win  (default 3), points_for_draw (default 1), points_for_loss (default 0)
--   Tiebreakers are a fixed order in the standings view (points -> wins ->
--   score difference -> points for -> name). Head-to-head or per-sport custom
--   tiebreakers are a v2 concern; do them in the app for now.
--
-- Row Level Security model
-- ------------------------
--   * Anyone signed in can read a league if they own it or are listed as a player.
--   * Only the owner (leagues.owner_id) can create/update/delete data.
--   * is_league_owner / can_view_league are SECURITY DEFINER helpers so policies
--     can check across tables without recursive RLS.
--   * The web app and SwiftUI app both use the anon/authenticated keys, so RLS is
--     enforced for both. The service_role key (server-side) bypasses RLS.
--
-- v2 ideas (deliberately NOT included): team rosters (team_members),
-- per-season rule overrides, head-to-head tiebreakers, soft deletes,
-- "result only for completed matches" trigger (needs an RPC to do atomically).
-- ============================================================================


-- ============================================================================
-- 1. Tables
-- ============================================================================

create table public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  display_name text not null default '',
  avatar_url   text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create table public.leagues (
  id            uuid primary key default gen_random_uuid(),
  name          text not null,
  sport         text not null, -- free-form: 'tennis', 'soccer', 'pickleball', ...
  owner_id      uuid not null references public.profiles (id) on delete cascade,
  scoring_rules jsonb not null default '{"points_for_win": 3, "points_for_draw": 1, "points_for_loss": 0, "allow_draws": true}'::jsonb,
  is_active     boolean not null default true,
  -- 8-character code players use to join the league (see join_league); unique
  join_code     text not null default upper(substr(md5(random()::text), 1, 8)),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create table public.seasons (
  id         uuid primary key default gen_random_uuid(),
  league_id  uuid not null references public.leagues (id) on delete cascade,
  name       text not null, -- e.g. 'Spring 2026'
  starts_at  date,
  ends_at    date,
  status     text not null default 'upcoming' check (status in ('upcoming', 'active', 'completed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint seasons_league_name_key unique (league_id, name),
  -- composite FK target so matches can reference (league_id, id)
  constraint seasons_league_id_id_key unique (league_id, id)
);

create table public.players (
  id         uuid primary key default gen_random_uuid(),
  league_id  uuid not null references public.leagues (id) on delete cascade,
  -- set to auth.uid() when the player joined with their account (join_league)
  profile_id uuid references public.profiles (id) on delete set null,
  name       text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- composite FK target so match_sides can reference (league_id, id)
  constraint players_league_id_id_key unique (league_id, id)
);

-- a user can appear at most once per league roster
create unique index players_league_profile_key
  on public.players (league_id, profile_id)
  where profile_id is not null;

create table public.teams (
  id         uuid primary key default gen_random_uuid(),
  league_id  uuid not null references public.leagues (id) on delete cascade,
  name       text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint teams_league_name_key unique (league_id, name),
  -- composite FK target so match_sides can reference (league_id, id)
  constraint teams_league_id_id_key unique (league_id, id)
);

create table public.matches (
  id           uuid primary key default gen_random_uuid(),
  -- denormalized for simple RLS and queries; enforced to equal the season's
  -- league by the composite FK below.
  league_id    uuid not null references public.leagues (id) on delete cascade,
  season_id    uuid not null,
  status       text not null default 'scheduled' check (status in ('scheduled', 'in_progress', 'completed', 'cancelled')),
  scheduled_at timestamptz,
  location     text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  -- a match's league must match its season's league
  constraint fk_matches_season_league
    foreign key (league_id, season_id)
    references public.seasons (league_id, id)
    on delete cascade,
  -- composite FK target so match_sides can reference (league_id, id)
  constraint matches_league_id_id_key unique (league_id, id)
);

create table public.match_sides (
  id          uuid primary key default gen_random_uuid(),
  match_id    uuid not null,
  -- denormalized copy of matches.league_id; the composite FKs below force it to
  -- agree with the match AND with the contestant's league.
  league_id   uuid not null,
  side_number smallint not null check (side_number in (1, 2)),
  team_id     uuid,
  player_id   uuid,
  -- exactly one contestant per side
  constraint chk_match_side_one_contestant check (num_nonnulls(team_id, player_id) = 1),
  -- side belongs to the match, and league matches the match's league
  constraint fk_match_sides_match
    foreign key (league_id, match_id)
    references public.matches (league_id, id)
    on delete cascade,
  -- contestant (team) must be in the same league as the match
  constraint fk_match_sides_team
    foreign key (league_id, team_id)
    references public.teams (league_id, id)
    on delete cascade,
  -- contestant (player) must be in the same league as the match
  constraint fk_match_sides_player
    foreign key (league_id, player_id)
    references public.players (league_id, id)
    on delete cascade,
  constraint match_sides_match_side_number_key unique (match_id, side_number)
);

create table public.match_results (
  -- 1:1 with matches: the match id IS the primary key
  match_id     uuid primary key references public.matches (id) on delete cascade,
  winner_side  smallint check (winner_side is null or winner_side in (1, 2)), -- null = draw
  side_1_score integer not null default 0 check (side_1_score >= 0),
  side_2_score integer not null default 0 check (side_2_score >= 0),
  -- optional per-period breakdown, e.g. tennis sets: {"side1": [6,4,6], "side2": [4,6,3]}
  details      jsonb,
  recorded_at  timestamptz not null default now()
);

create table public.brackets (
  id         uuid primary key default gen_random_uuid(),
  league_id  uuid not null references public.leagues (id) on delete cascade,
  season_id  uuid not null references public.seasons (id) on delete cascade,
  name       text not null default 'Playoffs',
  created_at timestamptz not null default now(),
  -- composite FK target so bracket_matches can reference (league_id, id)
  constraint brackets_league_id_id_key unique (league_id, id)
);

create table public.bracket_matches (
  id                uuid primary key default gen_random_uuid(),
  -- denormalized copy of brackets.league_id; the composite FK below forces it
  -- to agree with the bracket (same pattern as match_sides).
  league_id         uuid not null,
  bracket_id        uuid not null,
  round             smallint not null check (round >= 1),    -- 1 = first round, higher = later
  position          smallint not null check (position >= 0), -- 0-based slot within the round
  player_1_id       uuid,
  team_1_id         uuid,
  player_2_id       uuid,
  team_2_id         uuid,
  -- winner of an earlier-round bracket match feeds this side (advancing)
  source_match_1_id uuid,
  source_match_2_id uuid,
  winner_side       smallint check (winner_side is null or winner_side in (1, 2)),
  side_1_score      integer not null default 0 check (side_1_score >= 0),
  side_2_score      integer not null default 0 check (side_2_score >= 0),
  details           jsonb, -- reserved for sport-specific breakdowns later
  recorded_at       timestamptz,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  -- each side gets at most one input (contestant OR advancing winner OR bye)
  constraint chk_bracket_side_1_input check (num_nonnulls(player_1_id, team_1_id, source_match_1_id) <= 1),
  constraint chk_bracket_side_2_input check (num_nonnulls(player_2_id, team_2_id, source_match_2_id) <= 1),
  -- bracket match belongs to its bracket, and league matches the bracket's league
  constraint fk_bracket_match_bracket
    foreign key (league_id, bracket_id)
    references public.brackets (league_id, id)
    on delete cascade,
  -- advancing inputs must be matches of the SAME bracket
  constraint fk_bracket_match_source_1
    foreign key (bracket_id, source_match_1_id)
    references public.bracket_matches (bracket_id, id)
    on delete set null,
  constraint fk_bracket_match_source_2
    foreign key (bracket_id, source_match_2_id)
    references public.bracket_matches (bracket_id, id)
    on delete set null,
  -- seeded contestants must belong to the SAME league as the bracket
  constraint fk_bracket_match_player_1
    foreign key (league_id, player_1_id) references public.players (league_id, id) on delete set null,
  constraint fk_bracket_match_player_2
    foreign key (league_id, player_2_id) references public.players (league_id, id) on delete set null,
  constraint fk_bracket_match_team_1
    foreign key (league_id, team_1_id) references public.teams (league_id, id) on delete set null,
  constraint fk_bracket_match_team_2
    foreign key (league_id, team_2_id) references public.teams (league_id, id) on delete set null,
  -- composite FK target so a match can reference another match's id
  constraint bracket_matches_bracket_id_id_key unique (bracket_id, id)
);


-- ============================================================================
-- 2. Indexes
--    league_id lookups on seasons/players/teams/matches are already served by
--    their (league_id, id) unique constraints above, so no duplicate indexes.
-- ============================================================================

create index leagues_owner_id_idx  on public.leagues (owner_id);
create unique index leagues_join_code_idx on public.leagues (join_code);
create index matches_season_id_idx on public.matches (season_id);
create index matches_status_idx    on public.matches (status);
-- bracket_matches (bracket_id) is served by its unique (bracket_id, id)
create index brackets_season_id_idx on public.brackets (season_id);


-- ============================================================================
-- 3. Triggers
-- ============================================================================

-- keep updated_at fresh on every update
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger profiles_set_updated_at  before update on public.profiles       for each row execute function public.set_updated_at();
create trigger leagues_set_updated_at   before update on public.leagues        for each row execute function public.set_updated_at();
create trigger seasons_set_updated_at   before update on public.seasons        for each row execute function public.set_updated_at();
create trigger players_set_updated_at   before update on public.players        for each row execute function public.set_updated_at();
create trigger teams_set_updated_at     before update on public.teams          for each row execute function public.set_updated_at();
create trigger matches_set_updated_at   before update on public.matches        for each row execute function public.set_updated_at();
create trigger bracket_matches_set_updated_at before update on public.bracket_matches for each row execute function public.set_updated_at();

-- create a profile whenever a new auth user signs up
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'display_name', split_part(coalesce(new.email, ''), '@', 1))
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();


-- ============================================================================
-- 4. Helper functions used by RLS policies
--    (defined after the tables they read; SECURITY DEFINER avoids recursive RLS)
-- ============================================================================

create or replace function public.is_league_owner(p_league_id uuid)
returns boolean
language sql
security definer
set search_path = ''
stable
as $$
  select exists (
    select 1 from public.leagues l
    where l.id = p_league_id and l.owner_id = auth.uid()
  );
$$;

create or replace function public.can_view_league(p_league_id uuid)
returns boolean
language sql
security definer
set search_path = ''
stable
as $$
  select exists (
    select 1 from public.leagues l
    where l.id = p_league_id
      and (
        l.owner_id = auth.uid()
        or exists (
          select 1 from public.players p
          where p.league_id = l.id and p.profile_id = auth.uid()
        )
      )
  );
$$;

-- self-join: a signed-in user joins a league with its code. SECURITY DEFINER so
-- the roster insert bypasses RLS, but the league is looked up by code first, so
-- players can only add themselves to the league the code belongs to.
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

-- owners can replace the join code (the old one stops working immediately)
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


-- ============================================================================
-- 5. Row Level Security
-- ============================================================================

alter table public.profiles      enable row level security;
alter table public.leagues       enable row level security;
alter table public.seasons       enable row level security;
alter table public.players       enable row level security;
alter table public.teams         enable row level security;
alter table public.matches       enable row level security;
alter table public.match_sides   enable row level security;
alter table public.match_results enable row level security;
alter table public.brackets       enable row level security;
alter table public.bracket_matches enable row level security;

-- profiles: every signed-in user can read profiles (to resolve names); users
-- manage only their own row. The insert policy lets clients create their row
-- directly; the signup trigger normally does it server-side.
create policy "profiles_select_any_authenticated" on public.profiles
  for select to authenticated using (true);

create policy "profiles_insert_own" on public.profiles
  for insert to authenticated with check (auth.uid() = id);

create policy "profiles_update_own" on public.profiles
  for update to authenticated using (auth.uid() = id);

-- leagues: readable by owner + roster players, writable only by the owner
create policy "leagues_select_member" on public.leagues
  for select to authenticated using (public.can_view_league(id));

create policy "leagues_insert_owner" on public.leagues
  for insert to authenticated with check (owner_id = auth.uid());

-- NOTE: do NOT make this a single FOR ALL policy. WITH CHECK expressions of
-- multiple policies are ANDed, and is_league_owner(id) can never be true at
-- INSERT time (the row doesn't exist yet), which would block all league inserts.
-- INSERT is covered by leagues_insert_owner above; UPDATE/DELETE live here.
create policy "leagues_update_owner" on public.leagues
  for update to authenticated using (public.is_league_owner(id)) with check (public.is_league_owner(id));

create policy "leagues_delete_owner" on public.leagues
  for delete to authenticated using (public.is_league_owner(id));

-- seasons / players / teams / matches: same pattern, keyed off league_id
create policy "seasons_select_member" on public.seasons
  for select to authenticated using (public.can_view_league(league_id));

create policy "seasons_manage_owner" on public.seasons
  for all to authenticated using (public.is_league_owner(league_id)) with check (public.is_league_owner(league_id));

create policy "players_select_member" on public.players
  for select to authenticated using (public.can_view_league(league_id));

create policy "players_manage_owner" on public.players
  for all to authenticated using (public.is_league_owner(league_id)) with check (public.is_league_owner(league_id));

create policy "teams_select_member" on public.teams
  for select to authenticated using (public.can_view_league(league_id));

create policy "teams_manage_owner" on public.teams
  for all to authenticated using (public.is_league_owner(league_id)) with check (public.is_league_owner(league_id));

create policy "matches_select_member" on public.matches
  for select to authenticated using (public.can_view_league(league_id));

create policy "matches_manage_owner" on public.matches
  for all to authenticated using (public.is_league_owner(league_id)) with check (public.is_league_owner(league_id));

-- match_sides now carries league_id, so policies check it directly
create policy "match_sides_select_member" on public.match_sides
  for select to authenticated using (public.can_view_league(league_id));

create policy "match_sides_manage_owner" on public.match_sides
  for all to authenticated using (public.is_league_owner(league_id)) with check (public.is_league_owner(league_id));

-- match_results has no league_id; resolve it through the match
create policy "match_results_select_member" on public.match_results
  for select to authenticated using (
    exists (
      select 1 from public.matches m
      where m.id = match_id and public.can_view_league(m.league_id)
    )
  );

create policy "match_results_manage_owner" on public.match_results
  for all to authenticated using (
    exists (
      select 1 from public.matches m
      where m.id = match_id and public.is_league_owner(m.league_id)
    )
  ) with check (
    exists (
      select 1 from public.matches m
      where m.id = match_id and public.is_league_owner(m.league_id)
    )
  );

create policy "brackets_select_member" on public.brackets
  for select to authenticated using (public.can_view_league(league_id));

create policy "brackets_manage_owner" on public.brackets
  for all to authenticated using (public.is_league_owner(league_id)) with check (public.is_league_owner(league_id));

create policy "bracket_matches_select_member" on public.bracket_matches
  for select to authenticated using (public.can_view_league(league_id));

create policy "bracket_matches_manage_owner" on public.bracket_matches
  for all to authenticated using (public.is_league_owner(league_id)) with check (public.is_league_owner(league_id));


-- ============================================================================
-- 6. Grants
--    Supabase's default privileges usually already cover this; kept explicit
--    so the script is self-contained. RLS is the real gatekeeper.
-- ============================================================================

grant usage on schema public to anon, authenticated, service_role;
grant select on all tables in schema public to anon;
grant all on all tables in schema public to authenticated, service_role;
grant all on all functions in schema public to authenticated, service_role;

-- brackets arrived after the blanket grants above; kept explicit so the script
-- stays correct for fresh databases where the blanket grants ran first.
grant select on public.brackets, public.bracket_matches to anon;
grant all on public.brackets, public.bracket_matches to authenticated, service_role;

-- join RPCs are sensitive: only signed-in users, never anon
revoke execute on function public.join_league(text, text) from anon, public;
revoke execute on function public.regenerate_join_code(uuid) from anon, public;
grant execute on function public.join_league(text, text) to authenticated;
grant execute on function public.regenerate_join_code(uuid) to authenticated;


-- ============================================================================
-- 7. Standings view
--    One row per contestant (team or player) per season, computed only from
--    completed matches. Points come from the league's scoring_rules JSONB.
--    `security_invoker` (PostgreSQL 15+) makes the view respect each caller's
--    RLS so standings can't leak other leagues' data.
--    Note: sides with zero completed matches don't appear — the app can union
--    the roster in if it wants a full table with 0s.
-- ============================================================================

create or replace view public.standings
with (security_invoker = true)
as
select
  m.league_id,
  m.season_id,
  s.id                                                    as side_id,
  s.side_number,
  case when s.team_id is not null then 'team' else 'player' end as contestant_type,
  coalesce(t.name, p.name)                                as contestant_name,
  coalesce(t.id, p.id)                                    as contestant_id,
  count(r.match_id)                                       as played,
  count(*) filter (where r.winner_side = s.side_number)   as wins,
  count(*) filter (where r.match_id is not null and r.winner_side is null) as draws,
  count(*) filter (
    where r.match_id is not null and r.winner_side is not null and r.winner_side <> s.side_number
  )                                                       as losses,
  coalesce(sum(case when s.side_number = 1 then r.side_1_score else r.side_2_score end), 0) as points_for,
  coalesce(sum(case when s.side_number = 1 then r.side_2_score else r.side_1_score end), 0) as points_against,
  coalesce(sum(case when s.side_number = 1 then r.side_1_score else r.side_2_score end), 0)
    - coalesce(sum(case when s.side_number = 1 then r.side_2_score else r.side_1_score end), 0) as score_difference,
  count(*) filter (where r.winner_side = s.side_number)
      * coalesce((l.scoring_rules ->> 'points_for_win')::int, 3)
    + count(*) filter (where r.match_id is not null and r.winner_side is null)
      * coalesce((l.scoring_rules ->> 'points_for_draw')::int, 1)
    + count(*) filter (
        where r.match_id is not null and r.winner_side is not null and r.winner_side <> s.side_number
      ) * coalesce((l.scoring_rules ->> 'points_for_loss')::int, 0)
    as points
from public.match_sides s
join public.matches m  on m.id = s.match_id
join public.leagues l  on l.id = m.league_id
left join public.match_results r on r.match_id = m.id
left join public.teams t   on t.id = s.team_id
left join public.players p on p.id = s.player_id
where m.status = 'completed'
group by m.league_id, m.season_id, s.id, t.id, p.id, l.scoring_rules
order by points desc, wins desc, score_difference desc, points_for desc, contestant_name asc;


-- ============================================================================
-- Example queries (run after creating data):
--
--   -- standings for a season
--   select contestant_name, played, wins, draws, losses, points_for,
--          points_against, score_difference, points
--   from public.standings
--   where league_id = '<league uuid>' and season_id = '<season uuid>';
--
--   -- a match with its two sides and result
--   select m.id, m.status, ms.side_number,
--          coalesce(t.name, p.name) as contestant, r.side_1_score, r.side_2_score
--   from public.matches m
--   join public.match_sides ms on ms.match_id = m.id
--   left join public.match_results r on r.match_id = m.id
--   left join public.teams t   on t.id = ms.team_id
--   left join public.players p on p.id = ms.player_id
--   where m.season_id = '<season uuid>';
-- ============================================================================
