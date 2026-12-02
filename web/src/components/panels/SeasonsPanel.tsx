import { useState } from 'react'
import type { FormEvent } from 'react'
import { supabase } from '../../lib/supabase'
import type { Season } from '../../lib/types'

export default function SeasonsPanel({ leagueId, seasons, isOwner, reload }: {
  leagueId: string
  seasons: Season[]
  isOwner: boolean
  reload: () => Promise<void>
}) {
  const [name, setName] = useState('')
  const [startsAt, setStartsAt] = useState('')
  const [endsAt, setEndsAt] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)

  async function create(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    if (!name.trim()) return
    setBusy(true)
    setError('')
    const { error } = await supabase.from('seasons').insert({
      league_id: leagueId,
      name: name.trim(),
      starts_at: startsAt || null,
      ends_at: endsAt || null,
      status: 'upcoming',
    })
    setBusy(false)
    if (error) { setError(error.message); return }
    setName('')
    setStartsAt('')
    setEndsAt('')
    await reload()
  }

  return (
    <section>
      {isOwner && (
        <form className="card" onSubmit={create}>
          <h3>New season</h3>
          <input
            placeholder="Season name (e.g. Spring 2026)"
            value={name}
            onChange={(e) => setName(e.target.value)}
          />
          <div className="row">
            <label>
              Start
              <input type="date" value={startsAt} onChange={(e) => setStartsAt(e.target.value)} />
            </label>
            <label>
              End
              <input type="date" value={endsAt} onChange={(e) => setEndsAt(e.target.value)} />
            </label>
          </div>
          {error && <p className="error">{error}</p>}
          <button className="btn" type="submit" disabled={busy || !name.trim()}>
            {busy ? 'Creating…' : 'Create season'}
          </button>
        </form>
      )}

      <ul className="list">
        {seasons.length === 0 && <li className="empty">No seasons yet.</li>}
        {seasons.map((s) => (
          <li key={s.id} className="card">
            <div className="between">
              <strong>{s.name}</strong>
              <span className="pill">{s.status}</span>
            </div>
            {(s.starts_at || s.ends_at) && (
              <div className="muted small">{s.starts_at ?? '?'} → {s.ends_at ?? '?'}</div>
            )}
          </li>
        ))}
      </ul>
    </section>
  )
}
