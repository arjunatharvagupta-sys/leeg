-- ============================================================================
-- Playoff brackets — migration for an EXISTING database.
-- Paste this into the Supabase SQL Editor and run it (idempotent — safe to
-- re-run). For a fresh database, schema.sql already includes everything here.
--
-- What this adds:
--   1. brackets        — a single-elimination playoff bracket for a season
--      (a season can have several, e.g. "Men's Playoffs" / "Women's").
--   2. bracket_matches — the matches of a bracket. Each side (1 or 2) is
--      exactly one of:
--        * a seeded contestant (player_* / team_* — first round only)
--        * the winner of a previous round's bracket match (source_match_*)
--        * a bye (both null) — the other side auto-advances
--      Knockout scoring: winner_side is required once a result is recorded;
--      draws are not allowed.
--
-- Bracket matches live in their own tables, NOT in public.matches, so they
-- never pollute season standings or the matches tab. Seeding is done
-- client-side from the standings view (see web/src/lib/bracket.ts); this
-- migration only stores what the app generates.
-- ============================================================================

-- 1) Tables
create table if not exists public.brackets (
  id         uuid primary key default gen_random_uuid(),
  league_id  uuid not null references public.leagues (id) on delete cascade,
  season_id  uuid not null references public.seasons (id) on delete cascade,
  name       text not null default 'Playoffs',
  created_at timestamptz not null default now(),
  -- composite FK target so bracket_matches can reference (league_id, id)
  constraint brackets_league_id_id_key unique (league_id, id)
);

create table if not exists public.bracket_matches (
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

-- 2) Indexes
--    bracket_matches (bracket_id) is served by the unique (bracket_id, id)
--    constraint above; leagues lookups by brackets.league_id are served by the
--    unique (league_id, id) constraint.
create index if not exists brackets_season_id_idx on public.brackets (season_id);

-- 3) Triggers
create trigger bracket_matches_set_updated_at
  before update on public.bracket_matches
  for each row execute function public.set_updated_at();

-- 4) Row Level Security (same model as the rest of the schema)
alter table public.brackets       enable row level security;
alter table public.bracket_matches enable row level security;

create policy "brackets_select_member" on public.brackets
  for select to authenticated using (public.can_view_league(league_id));

create policy "brackets_manage_owner" on public.brackets
  for all to authenticated using (public.is_league_owner(league_id)) with check (public.is_league_owner(league_id));

create policy "bracket_matches_select_member" on public.bracket_matches
  for select to authenticated using (public.can_view_league(league_id));

create policy "bracket_matches_manage_owner" on public.bracket_matches
  for all to authenticated using (public.is_league_owner(league_id)) with check (public.is_league_owner(league_id));

-- 5) Grants (new tables get no default privileges)
grant select on public.brackets, public.bracket_matches to anon;
grant all on public.brackets, public.bracket_matches to authenticated, service_role;
