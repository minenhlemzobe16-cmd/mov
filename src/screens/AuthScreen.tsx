import { useState } from 'react'
import { ArrowLeft, ArrowRight, Check, Eye, EyeOff, Lock, Mail, User } from 'lucide-react'
import { Button, cn } from '../components/UI'
import { useAuth } from '../hooks/useAuth'
import type { UserRole } from '../lib/db.types'

export function AuthScreen() {
  const { signIn, signUp } = useAuth()
  const [mode, setMode] = useState<'signin' | 'signup'>('signup')
  const [role, setRole] = useState<UserRole>('customer')
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [fullName, setFullName] = useState('')
  const [vehicle, setVehicle] = useState('Panel van')
  const [plate, setPlate] = useState('')
  const [showPass, setShowPass] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const [done, setDone] = useState(false)

  const submit = async () => {
    setError(null)
    setBusy(true)
    try {
      if (mode === 'signup') {
        await signUp({ email, password, fullName, role, vehicle, plate })
      } else {
        await signIn(email, password)
      }
      setDone(true)
    } catch (e) {
      // Supabase/PostgREST errors are plain objects, not Error instances,
      // so pull the message out by hand instead of hiding it.
      const msg =
        e && typeof e === 'object' && 'message' in e
          ? String((e as { message: unknown }).message)
          : String(e)
      setError(msg || 'Something went wrong')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto px-5 pt-4">
        <div className="flex items-center gap-2.5">
          <div className="flex h-10 w-10 items-center justify-center rounded-2xl bg-brand-600 text-[17px] font-black text-white shadow-[0_8px_18px_-8px_rgba(11,95,214,1)]">
            M
          </div>
          <div>
            <p className="text-[20px] leading-none font-black tracking-tighter">MOVO</p>
            <p className="text-[11px] text-muted">Move anything. Like Uber.</p>
          </div>
        </div>

        <h1 className="mt-7 text-[26px] leading-tight font-black tracking-tight">
          {mode === 'signup' ? 'Create your account' : 'Welcome back'}
        </h1>
        <p className="mt-1 text-[13.5px] text-muted">
          {mode === 'signup'
            ? 'One account, two sides — you can move things and drive for MOVO.'
            : 'Sign in to keep moving.'}
        </p>

        {done ? (
          <div className="mt-8 rounded-2xl bg-brand-50 p-5 text-center">
            <span className="mx-auto flex h-12 w-12 items-center justify-center rounded-full bg-brand-600 text-white">
              <Check size={24} strokeWidth={3} />
            </span>
            <p className="mt-3 text-[15px] font-bold">Check your email</p>
            <p className="mt-1 text-[12.5px] text-muted">
              If email confirmation is on, confirm your address, then sign in.
            </p>
            <Button
              full
              className="mt-4"
              variant="soft"
              onClick={() => {
                setDone(false)
                setMode('signin')
              }}
            >
              Go to sign in
            </Button>
          </div>
        ) : (
          <>
            {mode === 'signup' && (
              <div className="mt-5">
                <p className="mb-2 text-[12.5px] font-bold text-muted">I want to</p>
                <div className="grid grid-cols-2 gap-2">
                  {(
                    [
                      ['customer', 'Move things', 'Request a truck or van'],
                      ['driver', 'Drive & earn', 'Bid on local jobs'],
                    ] as [UserRole, string, string][]
                  ).map(([value, title, sub]) => (
                    <button
                      key={value}
                      onClick={() => setRole(value)}
                      className={cn(
                        'press rounded-2xl border p-3 text-left',
                        role === value
                          ? 'border-brand-600 bg-brand-50 shadow-[0_8px_20px_-14px_rgba(11,95,214,1)]'
                          : 'border-line bg-white',
                      )}
                    >
                      <span
                        className={cn(
                          'block text-[13.5px] font-bold',
                          role === value ? 'text-brand-800' : 'text-ink',
                        )}
                      >
                        {title}
                      </span>
                      <span className="block text-[11px] text-muted">{sub}</span>
                    </button>
                  ))}
                </div>
              </div>
            )}

            {mode === 'signup' && (
              <Field
                icon={<User size={15} />}
                value={fullName}
                onChange={setFullName}
                placeholder="Full name"
              />
            )}

            <Field
              icon={<Mail size={15} />}
              value={email}
              onChange={setEmail}
              placeholder="you@email.com"
              type="email"
            />

            <div className="relative">
              <Lock size={15} className="absolute top-1/2 left-3 -translate-y-1/2 text-slate-400" />
              <input
                type={showPass ? 'text' : 'password'}
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="Password (min 6 characters)"
                className="input-field pl-9 pr-10"
              />
              <button
                onClick={() => setShowPass((s) => !s)}
                className="absolute top-1/2 right-3 -translate-y-1/2 text-slate-400"
                aria-label={showPass ? 'Hide password' : 'Show password'}
              >
                {showPass ? <EyeOff size={16} /> : <Eye size={16} />}
              </button>
            </div>

            {mode === 'signup' && role === 'driver' && (
              <div className="grid grid-cols-2 gap-2">
                <div>
                  <label className="mb-1 block text-[11.5px] font-bold text-muted">Vehicle</label>
                  <select
                    value={vehicle}
                    onChange={(e) => setVehicle(e.target.value)}
                    className="input-field appearance-none"
                  >
                    <option>Bakkie</option>
                    <option>Panel van</option>
                    <option>Eco van</option>
                    <option>8m truck</option>
                    <option>14m truck</option>
                  </select>
                </div>
                <div>
                  <label className="mb-1 block text-[11.5px] font-bold text-muted">Registration</label>
                  <input
                    value={plate}
                    onChange={(e) => setPlate(e.target.value.toUpperCase())}
                    placeholder="CA 123 456"
                    className="input-field"
                  />
                </div>
              </div>
            )}

            {error && (
              <p className="mt-3 rounded-xl bg-coral/10 px-3 py-2 text-[12.5px] font-semibold text-coral">
                {error}
              </p>
            )}

            <Button full size="lg" className="mt-4" disabled={busy} onClick={submit}>
              {busy ? 'Please wait…' : mode === 'signup' ? 'Create account' : 'Sign in'}
            </Button>

            <button
              onClick={() => {
                setMode(mode === 'signup' ? 'signin' : 'signup')
                setError(null)
              }}
              className="press mt-3 flex w-full items-center justify-center gap-1 text-[13px] font-bold text-brand-600"
            >
              {mode === 'signup' ? (
                'Already have an account? Sign in'
              ) : (
                <>
                  <ArrowLeft size={14} /> New here? Create an account
                </>
              )}
            </button>

            <p className="mt-4 text-center text-[11px] leading-relaxed text-slate-400">
              By continuing you agree to MOVO&apos;s terms. Movers are ID-checked and every trip is
              insured.
            </p>
          </>
        )}
      </div>

      <div className="safe-b shrink-0 border-t border-line bg-white px-5 py-3">
        <p className="flex items-center justify-center gap-1.5 text-[11.5px] text-muted">
          <ArrowRight size={12} /> New accounts sign in instantly after email confirmation
        </p>
      </div>
    </div>
  )
}

function Field({
  icon,
  value,
  onChange,
  placeholder,
  type = 'text',
}: {
  icon: React.ReactNode
  value: string
  onChange: (v: string) => void
  placeholder: string
  type?: string
}) {
  return (
    <div className="relative mt-3">
      <span className="absolute top-1/2 left-3 -translate-y-1/2 text-slate-400">{icon}</span>
      <input
        type={type}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        placeholder={placeholder}
        className="input-field pl-9"
      />
    </div>
  )
}
