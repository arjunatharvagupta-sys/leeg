import { useMemo } from 'react'
import type { MatchWithDetails, Player, ScoringRules, Season } from '../lib/types'
import type { SportDef } from '../lib/sports'
import { formatResultScore } from '../lib/tennis'
import { formatDate } from '../lib/format'

interface HistoryRow {
  seasonName: string
  opponent: string
  score: string
  outcome: 'W' | 'L' | 'D'
  date: string | null
}

export default function PlayerDetail({ player, players, matches, seasons, sport, scoringRules, onBack }: {
  player: Player
  players: Player[]
  matches: MatchWithDetails[]
  seasons: Season[]
  sport: SportDef
  scoringRules: ScoringRules | null
  onBack: () => void
}) {
  const stats = useMemo(() => {
    const played = matches.filter((m) => m.sides.some((s) => s.player_id === player.id) && m.result)
    let wins = 0
    let draws = 0
    let losses = 0
    const history: HistoryRow[] = []
    const byId = new Map(players.map((p) => [p.id, p]))

    for (const m of played) {
      const side = m.sides.find((s) => s.player_id === player.id)
      if (!side) continue
      const result = m.result!
      const outcome: HistoryRow['outcome'] =
        result.winner_side === null ? 'D' : result.winner_side === side.side_number ? 'W' : 'L'
      if (outcome === 'W') wins++
      else if (outcome === 'D') draws++
      else losses++

      const opponent = m.sides.find((s) => s.side_number !== side.side_number)
      const opponentName = opponent?.player_id ? byId.get(opponent.player_id)?.name ?? 'Unknown' : 'Unknown'
      history.push({
        seasonName: seasons.find((s) => s.id === m.season_id)?.name ?? 'Unknown season',
        opponent: opponentName,
        score: formatResultScore(result),
        outcome,
        date: formatDate(m.scheduled_at ?? m.created_at),
      })
    }

    history.sort((a, b) => (b.date ?? '').localeCompare(a.date ?? ''))

    const rules = scoringRules ?? sport.scoringRules
    const points =
      wins * (rules.points_for_win ?? 3) +
      draws * (rules.points_for_draw ?? 1) +
      losses * (rules.points_for_loss ?? 0)

    return { played: played.length, wins, draws, losses, points, history }
  }, [player.id, players, matches, seasons, sport, scoringRules])

  return (
    <section>
      <button className="link small" onClick={onBack}>← Back</button>
      <h1>{player.name}</h1>

      <div className="stats">
        <div className="stat"><strong>{stats.played}</strong><span>Played</span></div>
        <div className="stat"><strong>{stats.wins}</strong><span>Wins</span></div>
        <div className="stat"><strong>{stats.draws}</strong><span>Draws</span></div>
        <div className="stat"><strong>{stats.losses}</strong><span>Losses</span></div>
        <div className="stat"><strong>{stats.points}</strong><span>Points</span></div>
      </div>

      <h3>Match history</h3>
      {stats.history.length === 0 ? (
        <p className="empty">No completed matches yet.</p>
      ) : (
        <ul className="list">
          {stats.history.map((h, i) => (
            <li key={i} className="card between">
              <div>
                <div><strong>{h.opponent}</strong></div>
                <div className="muted small">{h.seasonName}{h.date ? ` · ${h.date}` : ''}</div>
              </div>
              <div className="history-right">
                <span className="muted small">{h.score}</span>
                <span className={`pill outcome outcome-${h.outcome.toLowerCase()}`}>{h.outcome}</span>
              </div>
            </li>
          ))}
        </ul>
      )}
    </section>
  )
}
