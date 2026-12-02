import { useState } from 'react'
import { supabase } from '../../lib/supabase'
import type { Player } from '../../lib/types'

export default function PlayersPanel({ players, joinCode, isOwner, onRegenerate, onOpen, reload }: {
  players: Player[]
  joinCode: string | null
  isOwner: boolean
  onRegenerate: () => Promise<void>
  onOpen: (p: Player) => void
  reload: () => Promise<void>
}) {
  const [error, setError] = useState('')

  async function remove(id: string) {
    if (!window.confirm('Remove this player from the league?')) return
    const { error } = await supabase.from('players').delete().eq('id', id)
    if (error) setError(error.message)
    await reload()
  }

  return (
    <section>
      {isOwner && (
        <div className="card">
          <h3>Join code</h3>
          <p className="muted small">
            Players join this league themselves from the leagues screen — share this code with them.
          </p>
          <div className="between">
            <code className="join-code">{joinCode ?? '—'}</code>
            <button className="btn btn-ghost btn-sm" onClick={onRegenerate}>New code</button>
          </div>
        </div>
      )}

      {error && <p className="error">{error}</p>}

      <ul className="list">
        {players.length === 0 && (
          <li className="empty">{isOwner ? 'No players yet — share the join code above.' : 'No players yet.'}</li>
        )}
        {players.map((p) => (
          <li key={p.id} className="card between">
            <button className="link" onClick={() => onOpen(p)}>{p.name}</button>
            {isOwner && (
              <button className="btn btn-ghost btn-sm" onClick={() => remove(p.id)}>Remove</button>
            )}
          </li>
        ))}
      </ul>
    </section>
  )
}
