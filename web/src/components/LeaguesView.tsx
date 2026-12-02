import { useEffect, useState } from 'react'
import type { FormEvent } from 'react'
import { supabase } from '../lib/supabase'
import { SPORTS, type SportDef } from '../lib/sports'
import type { League } from '../lib/types'

function formatDefaultsFor(sport: SportDef): Record<string, string> {
  const out: Record<string, string> = {}
  for (const f of sport.formatFields ?? []) out[f.key] = String(f.defaultValue)
  return out
}

export default function LeaguesView({ userId, onOpen }: { userId: string; onOpen: (id: string) => void }) {
  const [leagues, setLeagues] = useState<League[]>([])
  const [loading, setLoading] = useState(true)
  const [showForm, setShowForm] = useState(false)
  const [name, setName] = useState('')
  const [sportId, setSportId] = useState('tennis')
  const [formatValues, setFormatValues] = useState<Record<string, string>>(() => formatDefaultsFor(SPORTS[0]))
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const [showJoin, setShowJoin] = useState(false)
  const [joinCode, setJoinCode] = useState('')
  const [joinName, setJoinName] = useState('')
  const [joinError, setJoinError] = useState('')
  const [joinBusy, setJoinBusy] = useState(false)

  async function load() {
    setError('')
    const { data, error } = await supabase.from('leagues').select('*').order('created_at', { ascending: false })
    if (error) setError(error.message)
    setLeagues((data ?? []) as League[])
    setLoading(false)
  }

  useEffect(() => { load() }, [])

  // Prefill the join form with the user's profile name when available.
  useEffect(() => {
    let active = true
    supabase.from('profiles').select('display_name').eq('id', userId).maybeSingle()
      .then(({ data }) => {
        if (active && data?.display_name) setJoinName(data.display_name)
      })
    return () => { active = false }
  }, [userId])

  async function join(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    if (!joinCode.trim()) return
    setJoinBusy(true)
    setJoinError('')
    const { data, error } = await supabase.rpc('join_league', {
      code: joinCode.trim().toUpperCase(),
      display_name: joinName.trim(),
    })
    setJoinBusy(false)
    if (error) { setJoinError(error.message); return }
    setJoinCode('')
    setJoinName('')
    setShowJoin(false)
    await load()
    onOpen(data as string)
  }

  async function create(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    if (!name.trim()) return
    const sport = SPORTS.find((s) => s.id === sportId) ?? SPORTS[0]
    // Merge the chosen format options (if any) into the sport's scoring rules.
    const scoringRules = { ...sport.scoringRules }
    const format: Record<string, unknown> = {}
    for (const f of sport.formatFields ?? []) {
      const v = formatValues[f.key] ?? String(f.defaultValue)
      if (f.type === 'number') {
        const n = Number(v)
        format[f.key] = Number.isFinite(n) ? n : f.defaultValue
      } else {
        const n = Number(v)
        format[f.key] = Number.isInteger(n) ? n : v
      }
    }
    if (Object.keys(format).length > 0) scoringRules.format = format
    // Generate the id client-side so we know it without reading the row back:
    // chaining .select() after .insert() makes PostgREST use
    // `Prefer: return=representation`, which trips a known RLS quirk and
    // fails with 42501 even though the insert succeeds.
    const newId = crypto.randomUUID()
    setBusy(true)
    setError('')
    const { error } = await supabase.from('leagues')
      .insert({
        id: newId,
        name: name.trim(),
        sport: sport.id,
        owner_id: userId,
        scoring_rules: scoringRules,
      })
    setBusy(false)
    if (error) { setError(error.message); return }
    setName('')
    setShowForm(false)
    onOpen(newId)
  }

  return (
    <section className="leagues-view">
      <div className="page-intro">
        <div className="eyebrow">01 / YOUR COMPETITION DESK</div>
        <div className="hero-line">
          <h1>Your leagues<span className="accent-mark">_</span></h1>
          <p className="hero-copy">One sharp place for every fixture, result and rivalry. <strong>Make the season count.</strong></p>
        </div>
      </div>

      {!showForm && !showJoin && (
        <div className="action-strip">
          <div className="btn-row">
            <button className="btn" onClick={() => setShowForm(true)}>New league</button>
            <button className="btn btn-ghost" onClick={() => setShowJoin(true)}>Join league</button>
          </div>
          <span className="command-note">LIVE ROSTER / PRIVATE BY DEFAULT</span>
        </div>
      )}

      {showForm && (
        <form className="card" onSubmit={create}>
          <h3>New league</h3>
          <input
            placeholder="League name (e.g. Sunday Singles)"
            value={name}
            onChange={(e) => setName(e.target.value)}
          />
          <label className="field">
            Sport
            <select
              value={sportId}
              onChange={(e) => {
                const next = e.target.value
                setSportId(next)
                setFormatValues(formatDefaultsFor(SPORTS.find((s) => s.id === next) ?? SPORTS[0]))
              }}
            >
              {SPORTS.map((s) => (
                <option key={s.id} value={s.id} disabled={!s.enabled}>
                  {s.enabled ? s.label : `${s.label} (coming soon)`}
                </option>
              ))}
            </select>
          </label>
          {SPORTS.find((s) => s.id === sportId)?.formatFields && (
            <div className="format-fields">
              <h3>Match format</h3>
              {SPORTS.find((s) => s.id === sportId)!.formatFields!.map((f) => (
                <label className="field" key={f.key}>
                  {f.label}
                  {f.type === 'select' ? (
                    <select
                      value={formatValues[f.key] ?? String(f.defaultValue)}
                      onChange={(e) => setFormatValues((prev) => ({ ...prev, [f.key]: e.target.value }))}
                    >
                      {f.options?.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
                    </select>
                  ) : (
                    <input
                      type="number"
                      min={f.min}
                      max={f.max}
                      value={formatValues[f.key] ?? String(f.defaultValue)}
                      onChange={(e) => setFormatValues((prev) => ({ ...prev, [f.key]: e.target.value }))}
                    />
                  )}
                  {f.hint && <span className="muted small"> {f.hint}</span>}
                </label>
              ))}
            </div>
          )}
          {error && <p className="error">{error}</p>}
          <button className="btn" type="submit" disabled={busy || !name.trim()}>
            {busy ? 'Creating…' : 'Create league'}
          </button>
          <button type="button" className="link small" onClick={() => setShowForm(false)}>Cancel</button>
        </form>
      )}

      {showJoin && (
        <form className="card" onSubmit={join}>
          <h3>Join a league</h3>
          <label className="field">
            Join code
            <input
              placeholder="e.g. AB12CD34"
              value={joinCode}
              onChange={(e) => setJoinCode(e.target.value)}
              autoCapitalize="characters"
              autoCorrect="off"
              spellCheck={false}
            />
          </label>
          <label className="field">
            Your name (shown to other players)
            <input
              placeholder="Your name"
              value={joinName}
              onChange={(e) => setJoinName(e.target.value)}
            />
          </label>
          {joinError && <p className="error">{joinError}</p>}
          <button className="btn" type="submit" disabled={joinBusy || !joinCode.trim()}>
            {joinBusy ? 'Joining…' : 'Join league'}
          </button>
          <button type="button" className="link small" onClick={() => setShowJoin(false)}>Cancel</button>
        </form>
      )}

      {loading ? (
        <p className="empty">Loading…</p>
      ) : leagues.length === 0 ? (
        <p className="empty">No leagues yet — create one, or join a league with a code from someone else.</p>
      ) : (
        <ul className="list league-list">
          {leagues.map((l, index) => (
            <li key={l.id}>
              <button className="league-card" onClick={() => onOpen(l.id)}>
                <span className="league-index">{String(index + 1).padStart(2, '0')}</span>
                <span className="league-name">
                  <strong>{l.name}</strong>
                  <span>{SPORTS.find((s) => s.id === l.sport)?.label ?? l.sport} · OPEN DESK</span>
                </span>
                <span className="league-meta">ENTER / VIEW SEASON</span>
                <span className="league-arrow" aria-hidden="true">↗</span>
              </button>
            </li>
          ))}
        </ul>
      )}
    </section>
  )
}
