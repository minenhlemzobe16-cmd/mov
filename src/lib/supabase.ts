import { createClient } from '@supabase/supabase-js'

const url = (import.meta.env.VITE_SUPABASE_URL ?? '').trim()
const anonKey = (import.meta.env.VITE_SUPABASE_ANON_KEY ?? '').trim()

/** True when real Supabase credentials are present in .env.local */
export const isSupabaseConfigured = url.length > 0 && anonKey.length > 0

/** Set VITE_DEMO_MODE=true to run fully offline with fake data. */
export const isDemoMode = import.meta.env.VITE_DEMO_MODE === 'true' || !isSupabaseConfigured

export const supabase = createClient(
  url || 'https://demo.supabase.co',
  anonKey || 'demo-anon-key',
  {
    auth: {
      persistSession: true,
      autoRefreshToken: true,
      detectSessionInUrl: true,
      flowType: 'implicit',
    },
  },
)
