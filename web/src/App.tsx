import { useEffect, useState } from 'react'
import type { FormEvent } from 'react'
import type { Session } from '@supabase/supabase-js'
import { supabase, isConfigured } from './lib/supabase'
import type { Profile } from './lib/types'
import AuthScreen from './components/AuthScreen'
import LeaguesView from './components/LeaguesView'
import LeagueView from './components/LeagueView'

type View = { name: 'leagues' } | { name: 'league'; leagueId: string }

export default function App() {
  const [session, setSession] = useState<Session | null>(null)
  const [loading, setLoading] = useState(true)
  const [view, setView] = useState<View>({ name: 'leagues' })
  const [profile, setProfile] = useState<Profile | null>(null)
  const [editingName, setEditingName] = useState(false)
  const [nameDraft, setNameDraft] = useState('')
  const [nameBusy, setNameBusy] = useState(false)
  const [nameError, setNameError] = useState('')

  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => {
      setSession(data.session)
      setLoading(false)
    })
    const { data: sub } = supabase.auth.onAuthStateChange((_event, newSession) => {
      setSession(newSession)
    })
    return () => sub.subscription.unsubscribe()
  }, [])

  useEffect(() => {
    if (!session) return
    supabase.from('profiles').select('display_name').eq('id', session.user.id).maybeSingle()
      .then(({ data }) => setProfile((data as Profile | null) ?? null))
  }, [session?.user.id])

  async function saveName(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    if (!session) return
    const trimmed = nameDraft.trim()
    if (!trimmed) return
    setNameBusy(true)
    setNameError('')
    const { error } = await supabase.from('profiles')
      .update({ display_name: trimmed })
      .eq('id', session.user.id)
    setNameBusy(false)
    if (error) { setNameError(error.message); return }
    setProfile((p) => (p ? { ...p, display_name: trimmed } : p))
    setEditingName(false)
  }

  if (!isConfigured) return <SetupScreen />
  if (loading) return <div className="center"><p className="muted">Loading…</p></div>
  if (!session) return <AuthScreen />

  return (
    <div className="app">
      <header className="topbar">
        <button className="link brand" onClick={() => setView({ name: 'leagues' })}>Leeg</button>
        <span className="topbar-context">COMPETITION / 01</span>
        <span className="spacer" />
        <span className="muted small">
          {profile?.display_name || session.user.email}
          {!editingName && (
            <button
              className="link small"
              onClick={() => { setNameDraft(profile?.display_name ?? ''); setEditingName(true) }}
            >
              {' '}· Edit name
            </button>
          )}
        </span>
        <button className="btn btn-ghost btn-sm" onClick={() => supabase.auth.signOut()}>Sign out</button>
      </header>

      {editingName && (
        <form className="card" onSubmit={saveName}>
          <h3>Edit display name</h3>
          <p className="muted small">This is the name other players see when you join a league.</p>
          <input
            value={nameDraft}
            onChange={(e) => setNameDraft(e.target.value)}
            placeholder="Your name"
          />
          {nameError && <p className="error small">{nameError}</p>}
          <button className="btn" type="submit" disabled={nameBusy || !nameDraft.trim()}>
            {nameBusy ? 'Saving…' : 'Save name'}
          </button>
          <button type="button" className="link small" onClick={() => setEditingName(false)}>Cancel</button>
        </form>
      )}
      <main>
        {view.name === 'leagues' ? (
          <LeaguesView userId={session.user.id} onOpen={(leagueId) => setView({ name: 'league', leagueId })} />
        ) : (
          <LeagueView leagueId={view.leagueId} userId={session.user.id} onBack={() => setView({ name: 'leagues' })} />
        )}
      </main>
    </div>
  )
}

function SetupScreen() {
  return (
    <div className="center">
      <div className="card">
        <h1>Setup required</h1>
        <p>Create a <code>.env</code> file in the <code>web</code> folder (copy <code>.env.example</code>) with:</p>
        <pre>{`VITE_SUPABASE_URL=https://YOUR-PROJECT.supabase.co\nVITE_SUPABASE_PUBLISHABLE_KEY=your-publishable-key`}</pre>
        <p>Find both under <strong>Project Settings → API</strong> in your Supabase dashboard, then restart the dev server.</p>
      </div>
    </div>
  )
}
