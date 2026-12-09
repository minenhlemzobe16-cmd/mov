import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from 'react'
import type { Session, User } from '@supabase/supabase-js'
import { isDemoMode, supabase } from '../lib/supabase'
import { getProfile, updateProfile } from '../lib/db'
import type { ProfileRow, UserRole } from '../lib/db.types'

interface AuthValue {
  user: User | null
  session: Session | null
  profile: ProfileRow | null
  loading: boolean
  signUp: (input: {
    email: string
    password: string
    fullName: string
    role: UserRole
    vehicle?: string
    plate?: string
  }) => Promise<void>
  signIn: (email: string, password: string) => Promise<void>
  signOut: () => Promise<void>
  refreshProfile: () => Promise<void>
  setOnline: (online: boolean) => Promise<void>
}

const AuthContext = createContext<AuthValue | null>(null)

export function AuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<Session | null>(null)
  const [profile, setProfile] = useState<ProfileRow | null>(null)
  const [loading, setLoading] = useState(!isDemoMode)

  const loadProfile = useCallback(async (userId: string) => {
    const p = await getProfile(userId)
    setProfile(p)
  }, [])

  useEffect(() => {
    if (isDemoMode) {
      setLoading(false)
      return
    }
    let active = true
    supabase.auth.getSession().then(async ({ data }) => {
      if (!active) return
      setSession(data.session)
      if (data.session?.user) await loadProfile(data.session.user.id)
      setLoading(false)
    })

    const {
      data: { subscription },
    } = supabase.auth.onAuthStateChange(async (_event, nextSession) => {
      setSession(nextSession)
      if (nextSession?.user) await loadProfile(nextSession.user.id)
      else setProfile(null)
      setLoading(false)
    })

    return () => {
      active = false
      subscription.unsubscribe()
    }
  }, [loadProfile])

  const signUp = useCallback<AuthValue['signUp']>(
    async ({ email, password, fullName, role, vehicle, plate }) => {
      const { data, error } = await supabase.auth.signUp({
        email,
        password,
        options: {
          data: { full_name: fullName, role, vehicle, plate },
        },
      })
      if (error) throw error
      if (data.user) await loadProfile(data.user.id)
    },
    [loadProfile],
  )

  const signIn = useCallback<AuthValue['signIn']>(async (email, password) => {
    const { error } = await supabase.auth.signInWithPassword({ email, password })
    if (error) throw error
  }, [])

  const signOut = useCallback(async () => {
    await supabase.auth.signOut()
    setProfile(null)
  }, [])

  const refreshProfile = useCallback(async () => {
    if (session?.user) await loadProfile(session.user.id)
  }, [session, loadProfile])

  const setOnline = useCallback(
    async (online: boolean) => {
      if (!session?.user) return
      await updateProfile(session.user.id, { online })
      await loadProfile(session.user.id)
    },
    [session, loadProfile],
  )

  const value = useMemo<AuthValue>(
    () => ({
      user: session?.user ?? null,
      session,
      profile,
      loading,
      signUp,
      signIn,
      signOut,
      refreshProfile,
      setOnline,
    }),
    [session, profile, loading, signUp, signIn, signOut, refreshProfile, setOnline],
  )

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>
}

export function useAuth() {
  const ctx = useContext(AuthContext)
  if (!ctx) throw new Error('useAuth must be used inside AuthProvider')
  return ctx
}
