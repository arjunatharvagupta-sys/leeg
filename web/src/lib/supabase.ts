import { createClient } from '@supabase/supabase-js'

const url = import.meta.env.VITE_SUPABASE_URL as string | undefined
const publishableKey = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY as string | undefined

export const isConfigured = Boolean(url && publishableKey)

// createClient does not validate at construction time, so the placeholder values
// are harmless. When isConfigured is false the app renders a setup screen and
// never issues a request.
export const supabase = createClient(
  url ?? 'http://localhost:54321',
  publishableKey ?? 'missing-publishable-key',
)
