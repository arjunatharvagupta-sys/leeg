export interface Profile {
  id: string
  display_name: string
  avatar_url: string | null
}

export interface ScoringRules {
  points_for_win: number
  points_for_draw: number
  points_for_loss: number
  allow_draws: boolean
  /** Sport-specific match format, e.g. tennis: { bestOf, gamesPerSet, tiebreak, decider }. */
  format?: Record<string, unknown>
}

// --- Tennis match format -----------------------------------------------------

export interface TennisFormat {
  /** Match is first to win this many sets: 3 or 5. */
  bestOf: 3 | 5
  /** Games needed to win a set (e.g. 6). Sets are won by 2 games. */
  gamesPerSet: number
  /** 'standard' = 7-point tiebreak at games-per-set all; 'none' = keep playing (win by 2). */
  tiebreak: 'standard' | 'none'
  /** When sets are tied at match point: 'third_set' = play a full set, 'super_tiebreak' = 10-point match tiebreak. */
  decider: 'third_set' | 'super_tiebreak'
}

/** One set (or the 10-point match tiebreak) in a tennis result. */
export interface TennisSetDetail {
  /** Games won by side 1 (0 for a super tiebreak row). */
  s1: number
  /** Games won by side 2 (0 for a super tiebreak row). */
  s2: number
  /** Tiebreak points for a 7–6 set, or the match-tiebreak points when super is true. */
  tb1: number | null
  tb2: number | null
  /** True when this row is the 10-point match tiebreak instead of a set. */
  super?: boolean
}

export interface TennisResultDetails {
  type: 'tennis'
  sets: TennisSetDetail[]
  format: TennisFormat
}

export interface League {
  id: string
  name: string
  sport: string
  owner_id: string
  scoring_rules: ScoringRules | null
  is_active: boolean
  /** 8-character code players use to join the league. */
  join_code: string
  created_at: string
  updated_at: string
}

export type SeasonStatus = 'upcoming' | 'active' | 'completed'

export interface Season {
  id: string
  league_id: string
  name: string
  starts_at: string | null
  ends_at: string | null
  status: SeasonStatus
  created_at: string
  updated_at: string
}

export interface Player {
  id: string
  league_id: string
  profile_id: string | null
  name: string
  created_at: string
  updated_at: string
}

export interface Team {
  id: string
  league_id: string
  name: string
}

export type MatchStatus = 'scheduled' | 'in_progress' | 'completed' | 'cancelled'

export interface Match {
  id: string
  league_id: string
  season_id: string
  status: MatchStatus
  scheduled_at: string | null
  location: string | null
  created_at: string
  updated_at: string
}

export interface MatchSide {
  id: string
  match_id: string
  league_id: string
  side_number: 1 | 2
  team_id: string | null
  player_id: string | null
}

export interface MatchResult {
  match_id: string
  winner_side: 1 | 2 | null
  side_1_score: number
  side_2_score: number
  details: unknown
  recorded_at: string
}

export interface MatchWithDetails extends Match {
  sides: MatchSide[]
  result: MatchResult | null
}

export interface StandingRow {
  league_id: string
  season_id: string
  side_id: string
  side_number: number
  contestant_type: 'team' | 'player'
  contestant_name: string | null
  contestant_id: string | null
  played: number
  wins: number
  draws: number
  losses: number
  points_for: number
  points_against: number
  score_difference: number
  points: number
}

export interface Bracket {
  id: string
  league_id: string
  season_id: string
  name: string
  created_at: string
}

/** One slot of a knockout bracket. Each side is a seeded contestant (first
 * round), the winner of an earlier bracket match (advancing), or a bye. */
export interface BracketMatch {
  id: string
  bracket_id: string
  league_id: string
  /** 1 = first round; higher numbers are later rounds. */
  round: number
  /** 0-based slot within the round. */
  position: number
  player_1_id: string | null
  team_1_id: string | null
  player_2_id: string | null
  team_2_id: string | null
  source_match_1_id: string | null
  source_match_2_id: string | null
  winner_side: 1 | 2 | null
  side_1_score: number
  side_2_score: number
  details: unknown
  recorded_at: string | null
  created_at: string
  updated_at: string
}
