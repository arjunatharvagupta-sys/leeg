import type { ScoringRules } from './types'

export interface FormatField {
  key: string
  label: string
  type: 'select' | 'number'
  options?: { value: string; label: string }[]
  min?: number
  max?: number
  defaultValue: string | number
  hint?: string
}

export interface SportDef {
  id: string
  label: string
  enabled: boolean
  usesTeams: boolean
  scoringRules: ScoringRules
  /** Label for each side's score input when entering a result (e.g. "Sets won"). */
  scoreLabel: string
  /** Label for the score column in the standings table (e.g. "Sets"). */
  statLabel: string
  /** Optional league-format options shown in the create-league form. */
  formatFields?: FormatField[]
  /** Defaults for formatFields, stored under scoring_rules.format. */
  formatDefaults?: Record<string, string | number>
  note?: string
}

// To add a sport later, add an entry here and set enabled: true.
// The league, match, result, and standings screens adapt automatically:
//   - usesTeams switches contestants between players and teams
//   - scoringRules.allow_draws controls whether a tie is a valid result
//   - scoreLabel / statLabel drive the result form and standings column
export const SPORTS: SportDef[] = [
  {
    id: 'tennis',
    label: 'Tennis',
    enabled: true,
    usesTeams: false,
    scoringRules: { points_for_win: 1, points_for_draw: 0, points_for_loss: 0, allow_draws: false },
    scoreLabel: 'Sets won',
    statLabel: 'Sets',
    formatFields: [
      {
        key: 'bestOf', label: 'Format', type: 'select', defaultValue: '3',
        options: [
          { value: '3', label: 'Best of 3 (first to 2 sets)' },
          { value: '5', label: 'Best of 5 (first to 3 sets)' },
        ],
      },
      {
        key: 'gamesPerSet', label: 'Games per set', type: 'number', defaultValue: 6, min: 4, max: 10,
        hint: 'A set is won by this many games, by 2.',
      },
      {
        key: 'tiebreak', label: 'Tiebreak', type: 'select', defaultValue: 'standard',
        options: [
          { value: 'standard', label: '7-point tiebreak at 6–6' },
          { value: 'none', label: 'No tiebreak — keep playing (win by 2)' },
        ],
      },
      {
        key: 'decider', label: 'Final set at match point', type: 'select', defaultValue: 'third_set',
        options: [
          { value: 'third_set', label: 'Play a full final set' },
          { value: 'super_tiebreak', label: '10-point match tiebreak instead of the final set' },
        ],
      },
    ],
    formatDefaults: { bestOf: 3, gamesPerSet: 6, tiebreak: 'standard', decider: 'third_set' },
  },
  {
    id: 'pickleball',
    label: 'Pickleball',
    enabled: false,
    usesTeams: false,
    scoringRules: { points_for_win: 1, points_for_draw: 0, points_for_loss: 0, allow_draws: false },
    scoreLabel: 'Games won',
    statLabel: 'Games',
    note: 'Coming soon',
  },
  {
    id: 'soccer',
    label: 'Soccer',
    enabled: false,
    usesTeams: true,
    scoringRules: { points_for_win: 3, points_for_draw: 1, points_for_loss: 0, allow_draws: true },
    scoreLabel: 'Goals',
    statLabel: 'Goals',
    note: 'Coming soon',
  },
]

export function sportById(id: string | null | undefined): SportDef {
  return SPORTS.find((s) => s.id === id) ?? SPORTS[0]
}
