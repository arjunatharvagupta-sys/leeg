import { useState } from 'react'
import type { FormEvent } from 'react'
import { supabase } from '../../lib/supabase'
import { sportById, type SportDef } from '../../lib/sports'
import { formatResultScore, normalizeTennisFormat } from '../../lib/tennis'
import { formatDateTime, toLocalInputValue } from '../../lib/format'
import type { MatchSide, MatchStatus, MatchWithDetails, Player, ScoringRules, Season, Team } from '../../lib/types'
import TennisResultForm from './TennisResultForm'

interface Props {
  leagueId: string
  sportId: string
  scoringRules: ScoringRules | null
  seasons: Season[]
  players: Player[]
  teams: Team[]
  matches: MatchWithDetails[]
  isOwner: boolean
  reload: () => Promise<void>
}

export default function MatchesPanel({ leagueId, sportId, scoringRules, seasons, players, teams, matches, isOwner, reload }: Props) {
  const sport = sportById(sportId)
  const contestants = sport.usesTeams ? teams : players
  const contestantLabel = sport.usesTeams ? 'team' : 'player'

  const [seasonId, setSeasonId] = useState('')
  const [side1Id, setSide1Id] = useState('')
  const [side2Id, setSide2Id] = useState('')
  const [scheduledAt, setScheduledAt] = useState('')
  const [location, setLocation] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const [seasonFilter, setSeasonFilter] = useState('')

  async function createMatch(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    if (!seasonId || !side1Id || !side2Id || side1Id === side2Id) {
      setError(`Pick a season and two different ${contestantLabel}s.`)
      return
    }
    // Generate the match id client-side so we can reference it for the sides
    // without reading the row back: chaining .select() after .insert() makes
    // PostgREST use `Prefer: return=representation`, which trips a known RLS
    // quirk and fails with 42501 even though the insert succeeds.
    const newMatchId = crypto.randomUUID()
    setBusy(true)
    setError('')

    // 1) create the match (datetime-local input -> local time ISO)
    const { error: matchError } = await supabase.from('matches')
      .insert({
        id: newMatchId,
        league_id: leagueId,
        season_id: seasonId,
        status: 'scheduled',
        scheduled_at: scheduledAt ? new Date(scheduledAt).toISOString() : null,
        location: location.trim() || null,
      })
    if (matchError) {
      setBusy(false)
      setError(matchError.message)
      return
    }

    // 2) create its two sides (league_id must match the match's league)
    const { error: sidesError } = await supabase.from('match_sides').insert([
      { match_id: newMatchId, league_id: leagueId, side_number: 1, team_id: sport.usesTeams ? side1Id : null, player_id: sport.usesTeams ? null : side1Id },
      { match_id: newMatchId, league_id: leagueId, side_number: 2, team_id: sport.usesTeams ? side2Id : null, player_id: sport.usesTeams ? null : side2Id },
    ])
    if (sidesError) {
      await supabase.from('matches').delete().eq('id', newMatchId) // remove orphaned match
      setBusy(false)
      setError(sidesError.message)
      return
    }

    setBusy(false)
    setSide1Id('')
    setSide2Id('')
    setScheduledAt('')
    setLocation('')
    await reload()
  }

  async function removeMatch(id: string) {
    if (!window.confirm('Delete this match and its result?')) return
    const { error } = await supabase.from('matches').delete().eq('id', id)
    if (error) setError(error.message)
    await reload()
  }

  const filtered = seasonFilter ? matches.filter((m) => m.season_id === seasonFilter) : matches
  // Upcoming: not played yet, soonest first. Played: most recent first.
  const upcoming = filtered
    .filter((m) => m.status === 'scheduled' || m.status === 'in_progress')
    .sort((a, b) => (a.scheduled_at ?? a.created_at).localeCompare(b.scheduled_at ?? b.created_at))
  const played = filtered
    .filter((m) => m.status === 'completed')
    .sort((a, b) => (b.scheduled_at ?? b.created_at).localeCompare(a.scheduled_at ?? a.created_at))
  const cancelled = filtered
    .filter((m) => m.status === 'cancelled')
    .sort((a, b) => (b.scheduled_at ?? b.created_at).localeCompare(a.scheduled_at ?? a.created_at))

  function renderMatch(m: MatchWithDetails) {
    return (
      <MatchCard
        key={m.id}
        match={m}
        sportId={sportId}
        scoringRules={scoringRules}
        seasonName={seasons.find((s) => s.id === m.season_id)?.name ?? 'Unknown season'}
        players={players}
        teams={teams}
        isOwner={isOwner}
        onDelete={() => removeMatch(m.id)}
        onSaved={reload}
      />
    )
  }

  return (
    <section>
      {isOwner && (
        <form className="card" onSubmit={createMatch}>
          <h3>New match</h3>
          {seasons.length === 0 ? (
            <p className="muted small">Create a season first.</p>
          ) : contestants.length < 2 ? (
            <p className="muted small">Add at least two {contestantLabel}s first.</p>
          ) : (
            <>
              <label className="field">
                Season
                <select value={seasonId} onChange={(e) => setSeasonId(e.target.value)}>
                  <option value="">Choose…</option>
                  {seasons.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
                </select>
              </label>
              <div className="row">
                <label className="field">
                  {contestantLabel === 'team' ? 'Team 1' : 'Player 1'}
                  <select value={side1Id} onChange={(e) => setSide1Id(e.target.value)}>
                    <option value="">Choose…</option>
                    {contestants.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
                  </select>
                </label>
                <label className="field">
                  {contestantLabel === 'team' ? 'Team 2' : 'Player 2'}
                  <select value={side2Id} onChange={(e) => setSide2Id(e.target.value)}>
                    <option value="">Choose…</option>
                    {contestants.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
                  </select>
                </label>
              </div>
              <div className="row">
                <label className="field">
                  Date & time
                  <input
                    type="datetime-local"
                    value={scheduledAt}
                    onChange={(e) => setScheduledAt(e.target.value)}
                  />
                </label>
                <label className="field">
                  Location
                  <input
                    placeholder="e.g. Court 4"
                    value={location}
                    onChange={(e) => setLocation(e.target.value)}
                  />
                </label>
              </div>
              <button className="btn" type="submit" disabled={busy}>
                {busy ? 'Creating…' : 'Create match'}
              </button>
            </>
          )}
        </form>
      )}

      {error && <p className="error">{error}</p>}

      <label className="field">
        Season
        <select value={seasonFilter} onChange={(e) => setSeasonFilter(e.target.value)}>
          <option value="">All seasons</option>
          {seasons.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
        </select>
      </label>

      {filtered.length === 0 && (
        <p className="empty">{matches.length === 0 ? 'No matches yet.' : 'No matches in this season.'}</p>
      )}

      {upcoming.length > 0 && (
        <>
          <h3 className="list-title">Upcoming ({upcoming.length})</h3>
          <ul className="list">{upcoming.map(renderMatch)}</ul>
        </>
      )}

      {played.length > 0 && (
        <>
          <h3 className="list-title">Played ({played.length})</h3>
          <ul className="list">{played.map(renderMatch)}</ul>
        </>
      )}

      {cancelled.length > 0 && (
        <>
          <h3 className="list-title muted">Cancelled ({cancelled.length})</h3>
          <ul className="list">{cancelled.map(renderMatch)}</ul>
        </>
      )}
    </section>
  )
}

function statusLabel(s: MatchStatus): string {
  switch (s) {
    case 'scheduled': return 'Scheduled'
    case 'in_progress': return 'In progress'
    case 'completed': return 'Played'
    case 'cancelled': return 'Cancelled'
  }
}

function sideName(side: MatchSide | undefined, players: Player[], teams: Team[]): string {
  if (!side) return 'TBD'
  if (side.player_id) return players.find((p) => p.id === side.player_id)?.name ?? 'Unknown'
  if (side.team_id) return teams.find((t) => t.id === side.team_id)?.name ?? 'Unknown'
  return 'TBD'
}

function MatchCard({ match, sportId, scoringRules, seasonName, players, teams, isOwner, onDelete, onSaved }: {
  match: MatchWithDetails
  sportId: string
  scoringRules: ScoringRules | null
  seasonName: string
  players: Player[]
  teams: Team[]
  isOwner: boolean
  onDelete: () => void
  onSaved: () => Promise<void>
}) {
  const sport = sportById(sportId)
  const side1 = match.sides.find((s) => s.side_number === 1)
  const side2 = match.sides.find((s) => s.side_number === 2)
  const name1 = sideName(side1, players, teams)
  const name2 = sideName(side2, players, teams)
  const when = formatDateTime(match.scheduled_at)

  const [editing, setEditing] = useState(false)

  return (
    <li className="card">
      <div className="between">
        <span className="muted small">{seasonName} · {statusLabel(match.status)}</span>
        {isOwner && !editing && (
          <button className="link small" onClick={() => setEditing(true)}>Edit</button>
        )}
      </div>
      {(when || match.location) && (
        <div className="muted small">
          {when && <span>📅 {when}</span>}
          {when && match.location && <span> · </span>}
          {match.location && <span>📍 {match.location}</span>}
        </div>
      )}
      <div className="matchup">
        <span className={match.result?.winner_side === 1 ? 'winner' : ''}>{name1}</span>
        <span className="muted">
          {match.result ? formatResultScore(match.result) : 'vs'}
        </span>
        <span className={match.result?.winner_side === 2 ? 'winner' : ''}>{name2}</span>
      </div>

      {isOwner && editing && (
        <ScheduleForm match={match} onSaved={onSaved} onCancel={() => setEditing(false)} />
      )}

      {isOwner && side1 && side2 && !editing && (
        <ResultForm match={match} sport={sport} scoringRules={scoringRules} name1={name1} name2={name2} onSaved={onSaved} />
      )}

      {isOwner && !editing && (
        <button className="btn btn-ghost btn-sm" onClick={onDelete}>Delete</button>
      )}
    </li>
  )
}

function ScheduleForm({ match, onSaved, onCancel }: {
  match: MatchWithDetails
  onSaved: () => Promise<void>
  onCancel: () => void
}) {
  const [scheduledAt, setScheduledAt] = useState(() => toLocalInputValue(match.scheduled_at))
  const [location, setLocation] = useState(match.location ?? '')
  const [status, setStatus] = useState<MatchStatus>(match.status)
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const hasResult = !!match.result

  async function submit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    setBusy(true)
    setError('')
    const { error } = await supabase.from('matches')
      .update({
        scheduled_at: scheduledAt ? new Date(scheduledAt).toISOString() : null,
        location: location.trim() || null,
        // Once a result is recorded the match is completed; don't let editing
        // clobber that (the result form is the source of truth for status).
        ...(hasResult ? {} : { status }),
      })
      .eq('id', match.id)
    setBusy(false)
    if (error) { setError(error.message); return }
    await onSaved()
    onCancel()
  }

  return (
    <form className="result-form" onSubmit={submit}>
      <div className="row">
        <label className="field">
          Date & time
          <input type="datetime-local" value={scheduledAt} onChange={(e) => setScheduledAt(e.target.value)} />
        </label>
        <label className="field">
          Location
          <input placeholder="e.g. Court 4" value={location} onChange={(e) => setLocation(e.target.value)} />
        </label>
      </div>
      {!hasResult && (
        <label className="field">
          Status
          <select value={status} onChange={(e) => setStatus(e.target.value as MatchStatus)}>
            <option value="scheduled">Scheduled</option>
            <option value="in_progress">In progress</option>
            <option value="cancelled">Cancelled</option>
          </select>
        </label>
      )}
      {error && <p className="error small">{error}</p>}
      <button className="btn btn-sm" type="submit" disabled={busy}>{busy ? 'Saving…' : 'Save changes'}</button>
      <button type="button" className="link small" onClick={onCancel}>Cancel</button>
    </form>
  )
}

function ResultForm({ match, sport, scoringRules, name1, name2, onSaved }: {
  match: MatchWithDetails
  sport: SportDef
  scoringRules: ScoringRules | null
  name1: string
  name2: string
  onSaved: () => Promise<void>
}) {
  if (sport.id === 'tennis') {
    return (
      <TennisResultForm
        match={match}
        format={normalizeTennisFormat(scoringRules?.format)}
        name1={name1}
        name2={name2}
        onSaved={onSaved}
      />
    )
  }
  return (
    <GenericResultForm match={match} sport={sport} name1={name1} name2={name2} onSaved={onSaved} />
  )
}

function GenericResultForm({ match, sport, name1, name2, onSaved }: {
  match: MatchWithDetails
  sport: SportDef
  name1: string
  name2: string
  onSaved: () => Promise<void>
}) {
  const existing = match.result
  const [s1, setS1] = useState(existing ? String(existing.side_1_score) : '')
  const [s2, setS2] = useState(existing ? String(existing.side_2_score) : '')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)

  async function submit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    const v1 = Number(s1)
    const v2 = Number(s2)
    if (s1 === '' || s2 === '' || !Number.isInteger(v1) || !Number.isInteger(v2) || v1 < 0 || v2 < 0) {
      setError(`Enter whole numbers ≥ 0 for ${sport.scoreLabel.toLowerCase()}.`)
      return
    }
    if (!sport.scoringRules.allow_draws && v1 === v2) {
      setError('This sport has no draws — the two scores must differ.')
      return
    }
    const winner: 1 | 2 | null = v1 === v2 ? null : v1 > v2 ? 1 : 2
    setBusy(true)
    setError('')

    const { error: resultError } = await supabase.from('match_results').upsert(
      { match_id: match.id, winner_side: winner, side_1_score: v1, side_2_score: v2 },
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

  return (
    <form className="result-form" onSubmit={submit}>
      <div className="row">
        <label className="field">
          {name1} · {sport.scoreLabel}
          <input type="number" min={0} inputMode="numeric" value={s1} onChange={(e) => setS1(e.target.value)} />
        </label>
        <label className="field">
          {name2} · {sport.scoreLabel}
          <input type="number" min={0} inputMode="numeric" value={s2} onChange={(e) => setS2(e.target.value)} />
        </label>
      </div>
      {error && <p className="error small">{error}</p>}
      <button className="btn" type="submit" disabled={busy}>
        {busy ? 'Saving…' : existing ? 'Update result' : 'Save result'}
      </button>
    </form>
  )
}
