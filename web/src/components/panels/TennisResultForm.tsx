import { useState } from 'react'
import type { FormEvent } from 'react'
import { supabase } from '../../lib/supabase'
import type { MatchWithDetails, TennisFormat, TennisSetDetail } from '../../lib/types'
import { evaluateMatch, formatSetScore, isTennisDetails, setsToWin, validateSetRow } from '../../lib/tennis'

interface RowInput {
  s1: string
  s2: string
  tb1: string
  tb2: string
  super: boolean
}

function num(s: string): number {
  const n = Number(s)
  return Number.isFinite(n) ? n : 0
}

function isEmpty(row: RowInput): boolean {
  return row.s1 === '' && row.s2 === '' && row.tb1 === '' && row.tb2 === ''
}

function toDetail(r: RowInput): TennisSetDetail {
  return {
    s1: num(r.s1),
    s2: num(r.s2),
    tb1: r.tb1 === '' ? null : num(r.tb1),
    tb2: r.tb2 === '' ? null : num(r.tb2),
    super: r.super,
  }
}

function emptyRow(i: number, format: TennisFormat): RowInput {
  return {
    s1: '', s2: '', tb1: '', tb2: '',
    super: i === format.bestOf - 1 && format.decider === 'super_tiebreak',
  }
}

function initialRows(match: MatchWithDetails, format: TennisFormat): RowInput[] {
  const rows: RowInput[] = []
  if (match.result && isTennisDetails(match.result.details)) {
    for (const s of match.result.details.sets) {
      rows.push({
        s1: String(s.s1),
        s2: String(s.s2),
        tb1: s.tb1 == null ? '' : String(s.tb1),
        tb2: s.tb2 == null ? '' : String(s.tb2),
        super: !!s.super,
      })
    }
  }
  while (rows.length < format.bestOf) rows.push(emptyRow(rows.length, format))
  return rows
}

export default function TennisResultForm({ match, format, name1, name2, onSaved }: {
  match: MatchWithDetails
  format: TennisFormat
  name1: string
  name2: string
  onSaved: () => Promise<void>
}) {
  const maxRows = format.bestOf
  const [rows, setRows] = useState<RowInput[]>(() => initialRows(match, format))
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)

  function setRow(i: number, patch: Partial<RowInput>) {
    setRows((prev) => prev.map((r, idx) => (idx === i ? { ...r, ...patch } : r)))
  }

  function onGames(i: number, side: 's1' | 's2', value: string) {
    const next: RowInput = { ...rows[i], [side]: value }
    // When the set reaches games-per-set all (e.g. 6–6), reveal and prefill a
    // 7-point tiebreak: 7–5 for the set winner.
    if (format.tiebreak === 'standard' && next.tb1 === '' && next.tb2 === '') {
      const g1 = num(next.s1)
      const g2 = num(next.s2)
      const isTbSet =
        (g1 === format.gamesPerSet + 1 && g2 === format.gamesPerSet) ||
        (g2 === format.gamesPerSet + 1 && g1 === format.gamesPerSet)
      if (isTbSet) {
        next.tb1 = g1 > g2 ? '7' : '5'
        next.tb2 = g1 > g2 ? '5' : '7'
      }
    }
    setRow(i, next)
  }

  async function submit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    setError('')
    const details: TennisSetDetail[] = []
    for (let i = 0; i < rows.length; i++) {
      const row = rows[i]
      if (isEmpty(row)) continue
      const d = toDetail(row)
      const err = validateSetRow(d, format)
      if (err) {
        setError(row.super ? `Match tiebreak: ${err}` : `Set ${i + 1}: ${err}`)
        return
      }
      const before = evaluateMatch(details, format)
      if (before.winner != null) {
        setError(`The match was already decided after set ${details.length} — leave the later sets empty.`)
        return
      }
      details.push(d)
    }
    if (details.length === 0) {
      setError('Enter the score for at least one set.')
      return
    }
    const result = evaluateMatch(details, format)
    if (result.winner == null) {
      setError(`Enter enough sets to decide the match — first to ${setsToWin(format.bestOf)} sets.`)
      return
    }

    setBusy(true)
    const { error: resultError } = await supabase.from('match_results').upsert(
      {
        match_id: match.id,
        winner_side: result.winner,
        side_1_score: result.setsWon[0],
        side_2_score: result.setsWon[1],
        details: { type: 'tennis', sets: details, format },
      },
      { onConflict: 'match_id' },
    )
    if (resultError) { setBusy(false); setError(resultError.message); return }

    const { error: matchError } = await supabase.from('matches')
      .update({ status: 'completed' })
      .eq('id', match.id)
    setBusy(false)
    if (matchError) { setError(matchError.message); return }
    await onSaved()
  }

  const preview = rows
    .filter((r) => !isEmpty(r))
    .map(toDetail)
    .map(formatSetScore)
    .join(', ')

  return (
    <form className="result-form" onSubmit={submit}>
      <p className="muted small">
        {name1} vs {name2} — enter the game score of each set ({format.gamesPerSet} games, win by 2)
        {format.tiebreak === 'standard' ? ', 7-point tiebreak at 6–6' : ''}.
      </p>

      {rows.map((row, i) => {
        const isDecider = i === maxRows - 1 && format.decider === 'super_tiebreak'
        const isTbSet =
          format.tiebreak === 'standard' && !row.super &&
          ((num(row.s1) === format.gamesPerSet + 1 && num(row.s2) === format.gamesPerSet) ||
            (num(row.s2) === format.gamesPerSet + 1 && num(row.s1) === format.gamesPerSet))
        return (
          <div className="set-row" key={i}>
            <span className="set-label">
              {isDecider ? 'Decider' : `Set ${i + 1}`}
            </span>
            {row.super ? (
              <>
                <input
                  inputMode="numeric" placeholder="10"
                  value={row.tb1}
                  onChange={(e) => setRow(i, { tb1: e.target.value })}
                />
                <span className="muted">–</span>
                <input
                  inputMode="numeric" placeholder="8"
                  value={row.tb2}
                  onChange={(e) => setRow(i, { tb2: e.target.value })}
                />
                <span className="tb-label">match tiebreak (first to 10)</span>
              </>
            ) : (
              <>
                <input
                  inputMode="numeric" placeholder="6"
                  value={row.s1}
                  onChange={(e) => onGames(i, 's1', e.target.value)}
                />
                <span className="muted">–</span>
                <input
                  inputMode="numeric" placeholder="4"
                  value={row.s2}
                  onChange={(e) => onGames(i, 's2', e.target.value)}
                />
                {isTbSet && (
                  <>
                    <span className="tb-label">TB</span>
                    <input
                      className="tb-input" inputMode="numeric" placeholder="7"
                      value={row.tb1}
                      onChange={(e) => setRow(i, { tb1: e.target.value })}
                    />
                    <span className="muted">–</span>
                    <input
                      className="tb-input" inputMode="numeric" placeholder="5"
                      value={row.tb2}
                      onChange={(e) => setRow(i, { tb2: e.target.value })}
                    />
                  </>
                )}
              </>
            )}
            {isDecider && (
              <select
                className="set-decider"
                value={row.super ? 'super' : 'set'}
                onChange={(e) => {
                  const isSuper = e.target.value === 'super'
                  setRow(i, isSuper
                    ? { super: true, s1: '', s2: '' }
                    : { super: false, tb1: '', tb2: '' })
                }}
              >
                <option value="set">Full set</option>
                <option value="super">10-point match tiebreak</option>
              </select>
            )}
          </div>
        )
      })}

      {preview && <p className="score-preview">Score: {preview}</p>}
      {error && <p className="error small">{error}</p>}
      <button className="btn" type="submit" disabled={busy}>
        {busy ? 'Saving…' : match.result ? 'Update result' : 'Save result'}
      </button>
    </form>
  )
}
