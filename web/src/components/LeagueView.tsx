import { useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { sportById } from '../lib/sports'
import type { League, Season, Player, Team, Match, MatchSide, MatchResult, MatchWithDetails } from '../lib/types'
import SeasonsPanel from './panels/SeasonsPanel'
import PlayersPanel from './panels/PlayersPanel'
import MatchesPanel from './panels/MatchesPanel'
import StandingsPanel from './panels/StandingsPanel'
import BracketsPanel from './panels/BracketsPanel'
import PlayerDetail from './PlayerDetail'

type Tab = 'standings' | 'matches' | 'brackets' | 'players' | 'seasons'

const TABS: Tab[] = ['standings', 'matches', 'brackets', 'players', 'seasons']

export default function LeagueView({ leagueId, userId, onBack }: {
  leagueId: string
  userId: string
  onBack: () => void
}) {
  const [league, setLeague] = useState<League | null>(null)
  const [seasons, setSeasons] = useState<Season[]>([])
  const [players, setPlayers] = useState<Player[]>([])
  const [teams, setTeams] = useState<Team[]>([])
  const [matches, setMatches] = useState<MatchWithDetails[]>([])
  const [tab, setTab] = useState<Tab>('standings')
  const [selectedPlayer, setSelectedPlayer] = useState<Player | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')

  const sport = sportById(league?.sport)
  const isOwner = league?.owner_id === userId

  async function regenerateCode() {
    if (!window.confirm('Change the join code? The old code will stop working.')) return
    const { error } = await supabase.rpc('regenerate_join_code', { p_league_id: leagueId })
    if (error) setError(error.message)
    await load()
  }

  async function deleteLeague() {
    if (!league) return
    if (!window.confirm(`Delete "${league.name}" and all its seasons, players, matches, and results? This cannot be undone.`)) return
    const { error } = await supabase.from('leagues').delete().eq('id', leagueId)
    if (error) { setError(error.message); return }
    onBack()
  }

  async function load() {
    setError('')
    const { data: leagueData, error: leagueError } = await supabase
      .from('leagues')
      .select('*')
      .eq('id', leagueId)
      .maybeSingle()
    if (leagueError) { setError(leagueError.message); setLoading(false); return }
    setLeague(leagueData as League | null)

    const [seasonsRes, playersRes, teamsRes, matchesRes] = await Promise.all([
      supabase.from('seasons').select('*').eq('league_id', leagueId).order('created_at', { ascending: true }),
      supabase.from('players').select('*').eq('league_id', leagueId).order('name', { ascending: true }),
      supabase.from('teams').select('*').eq('league_id', leagueId).order('name', { ascending: true }),
      supabase.from('matches').select('*').eq('league_id', leagueId).order('created_at', { ascending: false }),
    ])

    setSeasons((seasonsRes.data ?? []) as Season[])
    setPlayers((playersRes.data ?? []) as Player[])
    setTeams((teamsRes.data ?? []) as Team[])

    const matchList = (matchesRes.data ?? []) as Match[]
    const matchIds = matchList.map((m) => m.id)
    let sides: MatchSide[] = []
    let results: MatchResult[] = []
    if (matchIds.length > 0) {
      const [sidesRes, resultsRes] = await Promise.all([
        supabase.from('match_sides').select('*').in('match_id', matchIds),
        supabase.from('match_results').select('*').in('match_id', matchIds),
      ])
      sides = (sidesRes.data ?? []) as MatchSide[]
      results = (resultsRes.data ?? []) as MatchResult[]
    }

    setMatches(matchList.map((m) => ({
      ...m,
      sides: sides.filter((s) => s.match_id === m.id).sort((a, b) => a.side_number - b.side_number),
      result: results.find((r) => r.match_id === m.id) ?? null,
    })))

    setLoading(false)
  }

  useEffect(() => { load() }, [leagueId])

  if (loading) return <div className="center"><p className="muted">Loading…</p></div>

  if (!league) {
    return (
      <div className="center">
        <div className="card">
          <p className="error">League not found or you do not have access to it.</p>
          <button className="link" onClick={onBack}>← Back to leagues</button>
        </div>
      </div>
    )
  }

  return (
    <section className="league-view">
      <div className="league-heading">
        <button className="link small" onClick={onBack}>← Leagues</button>
        <div className="eyebrow">02 / LEAGUE CONTROL ROOM</div>
        <div className="league-title-row">
          <h1>{league.name}<span className="accent-mark">_</span></h1>
          <span className="status-tag">{isOwner ? 'OWNER' : 'MEMBER'}</span>
        </div>
        <div className="league-context"><span>{sport.label}</span><span>·</span><span>{isOwner ? 'Private competition' : 'Shared competition'}</span></div>
      </div>
      {error && <p className="error">{error}</p>}

      {selectedPlayer ? (
        <PlayerDetail
          player={selectedPlayer}
          players={players}
          matches={matches}
          seasons={seasons}
          sport={sport}
          scoringRules={league.scoring_rules}
          onBack={() => setSelectedPlayer(null)}
        />
      ) : (
        <>
          <nav className="tabs">
            {TABS.map((t) => (
              <button key={t} className={tab === t ? 'tab active' : 'tab'} onClick={() => setTab(t)}>
                {t[0].toUpperCase() + t.slice(1)}
              </button>
            ))}
          </nav>

          {tab === 'standings' && (
            <StandingsPanel
              leagueId={leagueId}
              sportId={sport.id}
              seasons={seasons}
              players={players}
              onOpenPlayer={(id) => {
                const p = players.find((x) => x.id === id)
                if (p) setSelectedPlayer(p)
              }}
            />
          )}
          {tab === 'matches' && (
            <MatchesPanel
              leagueId={leagueId}
              sportId={sport.id}
              scoringRules={league.scoring_rules}
              seasons={seasons}
              players={players}
              teams={teams}
              matches={matches}
              isOwner={isOwner}
              reload={load}
            />
          )}
          {tab === 'brackets' && (
            <BracketsPanel
              leagueId={leagueId}
              sportId={sport.id}
              seasons={seasons}
              players={players}
              teams={teams}
              isOwner={isOwner}
            />
          )}
          {tab === 'players' && (
            <PlayersPanel
              players={players}
              joinCode={league.join_code}
              isOwner={isOwner}
              onRegenerate={regenerateCode}
              onOpen={setSelectedPlayer}
              reload={load}
            />
          )}
          {tab === 'seasons' && <SeasonsPanel leagueId={leagueId} seasons={seasons} isOwner={isOwner} reload={load} />}
        </>
      )}

      {isOwner && (
        <div className="card danger-zone">
          <h3>Danger zone</h3>
          <p className="muted small">Delete this league, its seasons, players, matches, and results. This cannot be undone.</p>
          <button className="btn btn-danger btn-sm" onClick={deleteLeague}>Delete league</button>
        </div>
      )}
    </section>
  )
}
