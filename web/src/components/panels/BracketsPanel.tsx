import { useEffect, useMemo, useState } from 'react'
import type { FormEvent } from 'react'
import { supabase } from '../../lib/supabase'
import { sportById } from '../../lib/sports'
import {
  buildBracket,
  finalMatch,
  isEnterable,
  resolveWinner,
  sideContestantId,
  sideInput,
  type RankedContestant,
} from '../../lib/bracket'
import type { Bracket, BracketMatch, Player, Season, StandingRow, Team } from '../../lib/types'

interface Props {
  leagueId: string
  sportId: string
  seasons: Season[]
  players: Player[]
  teams: Team[]
  isOwner: boolean
}

function standingsCmp(a: StandingRow, b: StandingRow): number {
  return (
    (b.points - a.points) ||
    (b.wins - a.wins) ||
    (b.score_difference - a.score_difference) ||
    (b.points_for - a.points_for) ||
    ((a.contestant_name ?? '').localeCompare(b.contestant_name ?? ''))
  )
}

function shuffle<T>(arr: T[]): T[] {
  for (let i = arr.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1))
    ;[arr[i], arr[j]] = [arr[j], arr[i]]
  }
  return arr
}

function friendly(msg: string): string {
  if (/does not exist/i.test(msg)) {
    return 'The brackets feature needs its database migration — run migration_brackets.sql in the Supabase SQL Editor, then reload.'
  }
  return msg
}

export default function BracketsPanel({ leagueId, sportId, seasons, players, teams, isOwner }: Props) {
  const sport = sportById(sportId)
  const [seasonId, setSeasonId] = useState('')
  const [standings, setStandings] = useState<StandingRow[]>([])
  const [brackets, setBrackets] = useState<Bracket[]>([])
  const [matches, setMatches] = useState<BracketMatch[]>([])
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState('')
  const [showForm, setShowForm] = useState(false)
  const [name, setName] = useState('Playoffs')
  const [mode, setMode] = useState<'seeded' | 'random'>('seeded')
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    if (!seasonId && seasons.length > 0) setSeasonId(seasons[0].id)
  }, [seasons, seasonId])

  async function load() {
    if (!seasonId) {
      setBrackets([])
      setMatches([])
      return
    }
    setLoading(true)
    setError('')
    const [sRes, bRes] = await Promise.all([
      supabase.from('standings').select('*').eq('league_id', leagueId).eq('season_id', seasonId),
      supabase
        .from('brackets')
        .select('*')
        .eq('league_id', leagueId)
        .eq('season_id', seasonId)
        .order('created_at', { ascending: true }),
    ])
    const firstErr = sRes.error?.message ?? bRes.error?.message ?? ''
    if (firstErr) {
      setError(friendly(firstErr))
      setLoading(false)
      return
    }
    setStandings(([...(sRes.data ?? [])] as StandingRow[]).sort(standingsCmp))
    const bracketList = (bRes.data ?? []) as Bracket[]
    setBrackets(bracketList)

    let matchList: BracketMatch[] = []
    if (bracketList.length > 0) {
      const { data, error: mErr } = await supabase
        .from('bracket_matches')
        .select('*')
        .in('bracket_id', bracketList.map((b) => b.id))
        .order('round', { ascending: true })
        .order('position', { ascending: true })
      if (mErr) {
        setError(friendly(mErr.message))
        setLoading(false)
        return
      }
      matchList = (data ?? []) as BracketMatch[]
    }
    setMatches(matchList)
    setLoading(false)
  }

  useEffect(() => { load() }, [leagueId, seasonId])

  // Seeding order: standings first, then unplayed roster members alphabetically.
  const ranked = useMemo<RankedContestant[]>(() => {
    const rows: RankedContestant[] = standings.map((r) => ({
      id: r.contestant_id ?? r.side_id,
      type: r.contestant_type,
      name: r.contestant_name ?? 'Unknown',
    }))
    const used = new Set(rows.map((r) => r.id))
    const roster = [...(sport.usesTeams ? teams : players)].sort((a, b) => a.name.localeCompare(b.name))
    for (const c of roster) {
      if (!used.has(c.id)) rows.push({ id: c.id, type: sport.usesTeams ? 'team' : 'player', name: c.name })
    }
    return rows
  }, [standings, players, teams, sport.usesTeams])

  async function generate(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    const roster = [...(sport.usesTeams ? teams : players)]
    if (roster.length < 2) {
      setError(`Need at least two ${sport.usesTeams ? 'teams' : 'players'} to generate a bracket.`)
      return
    }
    setBusy(true)
    setError('')
    // Seeded: standings order first, then unplayed roster members alphabetically.
    // Random: the full roster, shuffled — no seeds, no standings.
    const contestants: RankedContestant[] =
      mode === 'seeded'
        ? ranked
        : shuffle([...roster]).map((c) => ({
            id: c.id,
            type: sport.usesTeams ? 'team' : 'player',
            name: c.name,
          }))
    const built = buildBracket({
      leagueId,
      seasonId,
      name: name.trim() || 'Playoffs',
      ranked: contestants,
    })
    const { error: bErr } = await supabase.from('brackets').insert(built.bracket)
    if (bErr) {
      setBusy(false)
      setError(friendly(bErr.message))
      return
    }
    const { error: mErr } = await supabase.from('bracket_matches').insert(built.matches)
    if (mErr) {
      await supabase.from('brackets').delete().eq('id', built.bracket.id) // remove orphaned bracket
      setBusy(false)
      setError(friendly(mErr.message))
      return
    }
    setBusy(false)
    setName('Playoffs')
    setMode('seeded')
    setShowForm(false)
    await load()
  }

  async function removeBracket(b: Bracket) {
    if (!window.confirm(`Delete "${b.name}" and all its matches?`)) return
    const { error } = await supabase.from('brackets').delete().eq('id', b.id)
    if (error) setError(error.message)
    await load()
  }

  async function saveResult(m: BracketMatch, s1: number, s2: number): Promise<boolean> {
    const winner: 1 | 2 = s1 > s2 ? 1 : 2
    const { error } = await supabase
      .from('bracket_matches')
      .update({ winner_side: winner, side_1_score: s1, side_2_score: s2, recorded_at: new Date().toISOString() })
      .eq('id', m.id)
    if (error) {
      setError(error.message)
      return false
    }
    await load()
    return true
  }

  const byId = useMemo(() => new Map(matches.map((m) => [m.id, m])), [matches])

  function contestantName(id: string | null): string | null {
    if (!id) return null
    return (sport.usesTeams ? teams : players).find((c) => c.id === id)?.name ?? null
  }

  function sideLabel(m: BracketMatch, side: 1 | 2): { name: string; decided: boolean } {
    const input = sideInput(m, side)
    if (input.kind === 'bye') return { name: 'Bye', decided: false }
    if (input.kind === 'contestant') {
      return { name: contestantName(input.playerId ?? input.teamId) ?? 'Unknown', decided: true }
    }
    const cid = sideContestantId(m, side, byId)
    if (cid) return { name: contestantName(cid) ?? 'Unknown', decided: true }
    const src = byId.get(input.matchId)
    return { name: src ? `Winner of R${src.round} · #${src.position + 1}` : 'TBD', decided: false }
  }

  if (seasons.length === 0) {
    return <p className="empty">Create a season first, then generate a playoff bracket from its standings.</p>
  }

  function matchesByBracket(id: string): BracketMatch[] {
    return matches.filter((m) => m.bracket_id === id)
  }

  return (
    <section>
      <label className="field">
        Season
        <select value={seasonId} onChange={(e) => setSeasonId(e.target.value)}>
          {seasons.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
        </select>
      </label>

      {error && <p className="error">{error}</p>}

      {isOwner && !showForm && (
        <button className="btn" onClick={() => setShowForm(true)}>Generate bracket</button>
      )}

      {isOwner && showForm && (
        <form className="card" onSubmit={generate}>
          <h3>Generate bracket</h3>
          <label className="field">
            Name
            <input value={name} onChange={(e) => setName(e.target.value)} placeholder="Playoffs" />
          </label>
          <fieldset className="field">
            <span className="field-label">Ordering</span>
            <label className="radio">
              <input type="radio" name="bracket-mode" checked={mode === 'seeded'} onChange={() => setMode('seeded')} />
              Seeded — by standings, top seeds get byes
            </label>
            <label className="radio">
              <input type="radio" name="bracket-mode" checked={mode === 'random'} onChange={() => setMode('random')} />
              Random — shuffle the whole roster
            </label>
          </fieldset>
          <p className="muted small">
            {mode === 'seeded'
              ? `Seeded from this season's standings; unplayed ${sport.usesTeams ? 'teams' : 'players'} follow alphabetically.`
              : `Everyone on the roster gets a random slot — no seeds, no standings involved.`}
          </p>
          {(mode === 'seeded' ? ranked : sport.usesTeams ? teams : players).length < 2 && (
            <p className="muted small">Need at least two {sport.usesTeams ? 'teams' : 'players'} on the roster.</p>
          )}
          <button className="btn" type="submit" disabled={busy || (mode === 'seeded' ? ranked : sport.usesTeams ? teams : players).length < 2}>
            {busy ? 'Generating…' : 'Create bracket'}
          </button>
          <button type="button" className="link small" onClick={() => setShowForm(false)}>Cancel</button>
        </form>
      )}

      {loading ? (
        <p className="empty">Loading…</p>
      ) : brackets.length === 0 ? (
        <p className="empty">No brackets for this season yet.</p>
      ) : (
        brackets.map((b) => {
          const bm = matchesByBracket(b.id)
          const champ = finalMatch(bm)
          const champWinner = champ ? resolveWinner(champ) : null
          const champCid = champ && champWinner ? sideContestantId(champ, champWinner, byId) : null
          const champName = champCid ? contestantName(champCid) : null
          const rounds = [...new Set(bm.map((m) => m.round))].sort((a, b) => a - b)
          return (
            <div className="card" key={b.id}>
              <div className="between">
                <h3>{b.name}</h3>
                {isOwner && (
                  <button className="btn btn-ghost btn-sm" onClick={() => removeBracket(b)}>Delete</button>
                )}
              </div>
              {champName && <p className="champion">🏆 {champName} wins {b.name}!</p>}
              <div className="bracket">
                {rounds.map((r) => (
                  <div className="bracket-round" key={r}>
                    <h4 className="bracket-round-title">{r === rounds.length ? 'Final' : `Round ${r}`}</h4>
                    {bm
                      .filter((m) => m.round === r)
                      .sort((a, z) => a.position - z.position)
                      .map((m) => (
                        <BracketMatchCard
                          key={m.id}
                          match={m}
                          scoreLabel={sport.scoreLabel}
                          name1={sideLabel(m, 1)}
                          name2={sideLabel(m, 2)}
                          winner={resolveWinner(m)}
                          enterable={isEnterable(m)}
                          isOwner={isOwner}
                          onSave={saveResult}
                        />
                      ))}
                  </div>
                ))}
              </div>
            </div>
          )
        })
      )}
    </section>
  )
}

function BracketMatchCard({ match, scoreLabel, name1, name2, winner, enterable, isOwner, onSave }: {
  match: BracketMatch
  scoreLabel: string
  name1: { name: string; decided: boolean }
  name2: { name: string; decided: boolean }
  winner: 1 | 2 | null
  enterable: boolean
  isOwner: boolean
  onSave: (m: BracketMatch, s1: number, s2: number) => Promise<boolean>
}) {
  const [showForm, setShowForm] = useState(false)
  const [s1, setS1] = useState('')
  const [s2, setS2] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)

  async function submit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    const v1 = Number(s1)
    const v2 = Number(s2)
    if (s1 === '' || s2 === '' || !Number.isInteger(v1) || !Number.isInteger(v2) || v1 < 0 || v2 < 0) {
      setError(`Enter whole numbers ≥ 0 for ${scoreLabel.toLowerCase()}.`)
      return
    }
    if (v1 === v2) {
      setError('Knockout matches can’t be tied — the scores must differ.')
      return
    }
    setBusy(true)
    setError('')
    const ok = await onSave(match, v1, v2)
    setBusy(false)
    if (!ok) return
    setShowForm(false)
    setS1('')
    setS2('')
  }

  const hasResult = winner != null

  return (
    <div className="bracket-match">
      <div className="matchup">
        <span className={winner === 1 ? 'winner' : ''}>{name1.name}</span>
        <span className="muted small">
          {hasResult
            ? `${match.side_1_score}–${match.side_2_score}`
            : winner
              ? 'advances'
              : 'vs'}
        </span>
        <span className={winner === 2 ? 'winner' : ''}>{name2.name}</span>
      </div>

      {isOwner && enterable && !showForm && (
        <button className="link small" onClick={() => setShowForm(true)}>Enter result</button>
      )}
      {isOwner && hasResult && match.winner_side && !showForm && (
        <button className="link small" onClick={() => { setS1(String(match.side_1_score)); setS2(String(match.side_2_score)); setShowForm(true) }}>
          Update
        </button>
      )}

      {isOwner && showForm && (
        <form className="result-form" onSubmit={submit}>
          <div className="row">
            <label className="field">
              {name1.name} · {scoreLabel}
              <input type="number" min={0} inputMode="numeric" value={s1} onChange={(e) => setS1(e.target.value)} />
            </label>
            <label className="field">
              {name2.name} · {scoreLabel}
              <input type="number" min={0} inputMode="numeric" value={s2} onChange={(e) => setS2(e.target.value)} />
            </label>
          </div>
          {error && <p className="error small">{error}</p>}
          <button className="btn btn-sm" type="submit" disabled={busy}>{busy ? 'Saving…' : 'Save result'}</button>
          <button type="button" className="link small" onClick={() => setShowForm(false)}>Cancel</button>
        </form>
      )}
    </div>
  )
}
