import { useEffect, useState } from 'react'
import { supabase } from '../../lib/supabase'
import { sportById } from '../../lib/sports'
import type { Player, Season, StandingRow } from '../../lib/types'

export default function StandingsPanel({ leagueId, sportId, seasons, players, onOpenPlayer }: {
  leagueId: string
  sportId: string
  seasons: Season[]
  players: Player[]
  onOpenPlayer: (id: string) => void
}) {
  const sport = sportById(sportId)
  const [seasonId, setSeasonId] = useState('')
  const [rows, setRows] = useState<StandingRow[]>([])
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState('')

  useEffect(() => {
    if (!seasonId && seasons.length > 0) setSeasonId(seasons[0].id)
  }, [seasons, seasonId])

  useEffect(() => {
    if (!seasonId) { setRows([]); return }
    let active = true
    setLoading(true)
    setError('')
    supabase.from('standings')
      .select('*')
      .eq('league_id', leagueId)
      .eq('season_id', seasonId)
      .then(({ data, error }) => {
        if (!active) return
        setLoading(false)
        if (error) { setError(error.message); return }
        const list = (data ?? []) as StandingRow[]
        const sorted = [...list].sort((a, b) =>
          (b.points - a.points) ||
          (b.wins - a.wins) ||
          (b.score_difference - a.score_difference) ||
          (b.points_for - a.points_for) ||
          ((a.contestant_name ?? '').localeCompare(b.contestant_name ?? ''))
        )
        setRows(sorted)
      })
    return () => { active = false }
  }, [leagueId, seasonId])

  if (seasons.length === 0) {
    return <p className="empty">Create a season first, then add matches to see standings.</p>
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

      {loading ? (
        <p className="empty">Loading…</p>
      ) : rows.length === 0 ? (
        <p className="empty">No completed matches in this season yet.</p>
      ) : (
        <table className="standings">
          <thead>
            <tr>
              <th>#</th>
              <th>Name</th>
              <th>W</th>
              <th>L</th>
              <th>{sport.statLabel}</th>
              <th>Pts</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r, i) => {
              const isPlayer = r.contestant_type === 'player' && players.some((p) => p.id === r.contestant_id)
              return (
                <tr key={r.side_id}>
                  <td>{i + 1}</td>
                  <td>
                    {isPlayer && r.contestant_id ? (
                      <button className="link" onClick={() => onOpenPlayer(r.contestant_id!)}>
                        {r.contestant_name ?? '—'}
                      </button>
                    ) : (
                      r.contestant_name ?? '—'
                    )}
                  </td>
                  <td>{r.wins}</td>
                  <td>{r.losses}</td>
                  <td>{r.points_for}–{r.points_against}</td>
                  <td>{r.points}</td>
                </tr>
              )
            })}
          </tbody>
        </table>
      )}
    </section>
  )
}
