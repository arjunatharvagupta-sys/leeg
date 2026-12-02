import type { Bracket, BracketMatch } from './types'

export interface RankedContestant {
  id: string
  type: 'player' | 'team'
  name: string
}

export function nextPowerOfTwo(n: number): number {
  let p = 1
  while (p < n) p *= 2
  return p
}

/**
 * Standard single-elimination seed order for a p-slot bracket, e.g.
 * [1, 8, 4, 5, 2, 7, 3, 6] for p = 8. Seeds 1 and 2 can only meet in the
 * final; with byes (teams beyond the field size) the top seeds get them.
 */
export function seedOrder(p: number): number[] {
  let order = [1]
  for (let size = 2; size <= p; size *= 2) {
    order = order.flatMap((x) => [x, size + 1 - x])
  }
  return order
}

export interface BuiltBracket {
  bracket: Bracket
  matches: BracketMatch[]
}

function nowIso(): string {
  return new Date().toISOString()
}

function matchRow(
  bracketId: string,
  leagueId: string,
  round: number,
  position: number,
  c1: RankedContestant | null,
  c2: RankedContestant | null,
  source1: string | null,
  source2: string | null,
): BracketMatch {
  const now = nowIso()
  return {
    id: crypto.randomUUID(),
    bracket_id: bracketId,
    league_id: leagueId,
    round,
    position,
    player_1_id: c1?.type === 'player' ? c1.id : null,
    team_1_id: c1?.type === 'team' ? c1.id : null,
    player_2_id: c2?.type === 'player' ? c2.id : null,
    team_2_id: c2?.type === 'team' ? c2.id : null,
    source_match_1_id: source1,
    source_match_2_id: source2,
    winner_side: null,
    side_1_score: 0,
    side_2_score: 0,
    details: null,
    recorded_at: null,
    created_at: now,
    updated_at: now,
  }
}

/**
 * Build a complete single-elimination bracket from a ranked contestant list
 * (standings order first, unplayed roster members after). Ids are generated
 * client-side so the caller can insert the bracket and its matches without
 * reading rows back. Round 1 pairs adjacent seeds; every later-round match
 * takes the winners of two previous-round matches as its inputs.
 */
export function buildBracket(opts: {
  leagueId: string
  seasonId: string
  name: string
  ranked: RankedContestant[]
  bracketId?: string
}): BuiltBracket {
  const { leagueId, seasonId, name, ranked } = opts
  const bracketId = opts.bracketId ?? crypto.randomUUID()
  const bracket: Bracket = {
    id: bracketId,
    league_id: leagueId,
    season_id: seasonId,
    name,
    created_at: nowIso(),
  }

  const n = ranked.length
  const p = nextPowerOfTwo(n)
  // slot index -> ranked contestant, or null for a bye
  const slots: (RankedContestant | null)[] = seedOrder(p).map((seed) =>
    seed <= n ? ranked[seed - 1] : null,
  )

  const matches: BracketMatch[] = []
  for (let i = 0; i < p / 2; i++) {
    matches.push(matchRow(bracketId, leagueId, 1, i, slots[2 * i], slots[2 * i + 1], null, null))
  }

  let round = 2
  let prev = matches
  while (prev.length > 1) {
    const next: BracketMatch[] = []
    for (let i = 0; i < Math.floor(prev.length / 2); i++) {
      next.push(matchRow(bracketId, leagueId, round, i, null, null, prev[2 * i].id, prev[2 * i + 1].id))
    }
    matches.push(...next)
    prev = next
    round++
  }

  return { bracket, matches }
}

// --- Resolution helpers (all pure; given the full match set of a bracket) ----

export type SideInput =
  | { kind: 'contestant'; playerId: string | null; teamId: string | null }
  | { kind: 'source'; matchId: string }
  | { kind: 'bye' }

export function sideInput(m: BracketMatch, side: 1 | 2): SideInput {
  const pid = side === 1 ? m.player_1_id : m.player_2_id
  const tid = side === 1 ? m.team_1_id : m.team_2_id
  const src = side === 1 ? m.source_match_1_id : m.source_match_2_id
  if (src) return { kind: 'source', matchId: src }
  if (pid || tid) return { kind: 'contestant', playerId: pid, teamId: tid }
  return { kind: 'bye' }
}

/**
 * The winner of a match: the recorded winner, or the non-bye side when the
 * other side is a bye. Null when undecided.
 */
export function resolveWinner(m: BracketMatch): 1 | 2 | null {
  if (m.winner_side) return m.winner_side
  if (sideInput(m, 1).kind === 'bye') return 2
  if (sideInput(m, 2).kind === 'bye') return 1
  return null
}

/** The contestant id occupying a side (following advancing winners through
 * earlier rounds), or null when the side is undecided or a bye. */
export function sideContestantId(
  m: BracketMatch,
  side: 1 | 2,
  byId: Map<string, BracketMatch>,
): string | null {
  const input = sideInput(m, side)
  if (input.kind === 'contestant') return input.playerId ?? input.teamId
  if (input.kind === 'bye') return null
  const src = byId.get(input.matchId)
  if (!src) return null
  const w = resolveWinner(src)
  if (w == null) return null
  return sideContestantId(src, w, byId)
}

/** True when a side has a real input (contestant or advancing winner). */
export function sideIsOpen(m: BracketMatch, side: 1 | 2): boolean {
  return sideInput(m, side).kind !== 'bye'
}

/** Whether a result can be entered: both sides are open and no winner yet. */
export function isEnterable(m: BracketMatch): boolean {
  return sideIsOpen(m, 1) && sideIsOpen(m, 2) && resolveWinner(m) == null
}

/** The final round's match — its winner is the bracket champion. */
export function finalMatch(matches: BracketMatch[]): BracketMatch | null {
  if (matches.length === 0) return null
  return matches.reduce((a, b) => (b.round > a.round ? b : a))
}
