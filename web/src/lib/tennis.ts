import type { MatchResult, TennisFormat, TennisResultDetails, TennisSetDetail } from './types'

export const DEFAULT_TENNIS_FORMAT: TennisFormat = {
  bestOf: 3,
  gamesPerSet: 6,
  tiebreak: 'standard',
  decider: 'third_set',
}

/** Coerce whatever is stored in scoring_rules.format (or nothing) into a valid format. */
export function normalizeTennisFormat(raw: unknown): TennisFormat {
  const r = (raw ?? {}) as Partial<Record<keyof TennisFormat, unknown>>
  const bestOf = Number(r.bestOf) === 5 ? 5 : 3
  const gps = Number(r.gamesPerSet)
  const gamesPerSet = Number.isFinite(gps) && gps >= 4 ? gps : DEFAULT_TENNIS_FORMAT.gamesPerSet
  const tiebreak = r.tiebreak === 'none' ? 'none' : 'standard'
  const decider = r.decider === 'super_tiebreak' ? 'super_tiebreak' : 'third_set'
  return { bestOf, gamesPerSet, tiebreak, decider }
}

export function setsToWin(bestOf: number): number {
  return Math.floor(bestOf / 2) + 1
}

function isEmptyRow(r: TennisSetDetail): boolean {
  return r.s1 === 0 && r.s2 === 0 && r.tb1 == null && r.tb2 == null
}

/**
 * Validate one set row. Returns null when valid, otherwise an error message.
 * A row is skipped (valid, unplayed) when it is empty.
 */
export function validateSetRow(r: TennisSetDetail, format: TennisFormat): string | null {
  if (isEmptyRow(r)) return null

  if (r.super) {
    // 10-point match tiebreak: first to 10, win by 2.
    const t1 = r.tb1
    const t2 = r.tb2
    if (t1 == null || t2 == null) return 'Enter both match-tiebreak scores.'
    if (t1 < 0 || t2 < 0) return 'Tiebreak scores must be ≥ 0.'
    if (t1 === t2) return 'A match tiebreak cannot be tied.'
    if (Math.max(t1, t2) < 10) return 'A match tiebreak goes to 10 points.'
    if (Math.abs(t1 - t2) < 2) return 'A match tiebreak is won by 2 points.'
    return null
  }

  const max = Math.max(r.s1, r.s2)
  const min = Math.min(r.s1, r.s2)
  const diff = max - min

  // Tiebreak set: games-per-set + 1 to games-per-set (e.g. 7–6).
  const isTiebreakSet = format.tiebreak === 'standard' && max === format.gamesPerSet + 1 && min === format.gamesPerSet

  if (!isTiebreakSet) {
    if (max < format.gamesPerSet) return `A set goes to ${format.gamesPerSet} games — enter the full set score.`
    if (diff < 2) return 'A set is won by 2 games.'
  }

  if (isTiebreakSet) {
    const t1 = r.tb1
    const t2 = r.tb2
    if (t1 == null || t2 == null) return 'Enter the tiebreak points (e.g. 7–5).'
    if (t1 < 0 || t2 < 0) return 'Tiebreak points must be ≥ 0.'
    if (t1 === t2) return 'A tiebreak cannot be tied.'
    if (Math.max(t1, t2) < 7) return 'A tiebreak goes to 7 points.'
    if (Math.abs(t1 - t2) < 2) return 'A tiebreak is won by 2 points.'
    if ((t1 > t2 ? 1 : 2) !== (r.s1 > r.s2 ? 1 : 2)) return 'The tiebreak winner must match the set winner.'
  }
  return null
}

export interface MatchEval {
  winner: 1 | 2 | null
  setsWon: [number, number]
}

/** Count sets won and decide the match winner from the entered rows. */
export function evaluateMatch(sets: TennisSetDetail[], format: TennisFormat): MatchEval {
  let w1 = 0
  let w2 = 0
  for (const s of sets) {
    if (s.super) {
      if (s.tb1 != null && s.tb2 != null) {
        if (s.tb1 > s.tb2) w1 += 1
        else if (s.tb2 > s.tb1) w2 += 1
      }
      continue
    }
    if (s.s1 > s.s2) w1 += 1
    else if (s.s2 > s.s1) w2 += 1
  }
  const target = setsToWin(format.bestOf)
  return { winner: w1 >= target ? 1 : w2 >= target ? 2 : null, setsWon: [w1, w2] }
}

/** Standard tennis notation for one set, e.g. "6–4", "7–6(5)", "10–8" for a match tiebreak. */
export function formatSetScore(s: TennisSetDetail): string {
  if (s.super) {
    return `${s.tb1 ?? 0}–${s.tb2 ?? 0}`
  }
  if (s.tb1 != null && s.tb2 != null) {
    const tb = s.s1 > s.s2 ? s.tb1 : s.tb2
    return `${s.s1}–${s.s2}(${tb})`
  }
  return `${s.s1}–${s.s2}`
}

/** Full match score, e.g. "6–4, 3–6, 7–6(5)". */
export function formatMatchScore(details: TennisResultDetails): string {
  return details.sets.map(formatSetScore).join(', ')
}

export function isTennisDetails(d: unknown): d is TennisResultDetails {
  return !!d && typeof d === 'object' && (d as TennisResultDetails).type === 'tennis'
}

/** Display score for a match card: tennis notation when available, else sets won. */
export function formatResultScore(result: MatchResult): string {
  if (isTennisDetails(result.details)) {
    const setsWon = result.details.sets.reduce(
      (acc, s) => {
        const w = s.super ? (s.tb1 ?? 0) > (s.tb2 ?? 0) : s.s1 > s.s2
        if (w) acc[0] += 1
        else acc[1] += 1
        return acc
      },
      [0, 0],
    )
    return `${setsWon[0]}–${setsWon[1]} · ${formatMatchScore(result.details)}`
  }
  return `${result.side_1_score}–${result.side_2_score}`
}
