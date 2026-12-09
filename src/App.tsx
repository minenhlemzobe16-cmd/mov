import { useEffect, useState } from 'react'
import { BatteryMedium, Signal, Wifi } from 'lucide-react'
import { StoreProvider, useStore } from './store'
import { AuthProvider, useAuth } from './hooks/useAuth'
import { CustomerApp } from './screens/CustomerApp'
import { DriverApp } from './screens/DriverApp'
import { AuthScreen } from './screens/AuthScreen'
import { Toast } from './components/UI'
import { isLive } from './lib/backend'

function StatusBar({ dark = false }: { dark?: boolean }) {
  const [time, setTime] = useState(() =>
    new Date().toLocaleTimeString('en-ZA', { hour: '2-digit', minute: '2-digit', hour12: false }),
  )
  useEffect(() => {
    const t = setInterval(() => {
      setTime(
        new Date().toLocaleTimeString('en-ZA', {
          hour: '2-digit',
          minute: '2-digit',
          hour12: false,
        }),
      )
    }, 20000)
    return () => clearInterval(t)
  }, [])
  return (
    <div
      className={`flex h-9 shrink-0 items-center justify-between px-6 text-[12.5px] font-semibold ${
        dark ? 'text-white' : 'text-ink'
      }`}
    >
      <span className="tnum">{time}</span>
      <span className="flex items-center gap-1.5 opacity-90">
        <Signal size={13} strokeWidth={2.6} />
        <Wifi size={13} strokeWidth={2.6} />
        <BatteryMedium size={15} strokeWidth={2.2} />
      </span>
    </div>
  )
}

function RoleToggle({ compact }: { compact?: boolean }) {
  const { role, setRole } = useStore()
  return (
    <div
      className={`inline-flex rounded-full p-1 ${
        compact ? 'bg-white/10 backdrop-blur' : 'bg-white/10 backdrop-blur'
      }`}
    >
      {(['customer', 'driver'] as const).map((r) => (
        <button
          key={r}
          onClick={() => setRole(r)}
          className={`rounded-full font-bold transition-all ${
            compact ? 'px-3 py-1.5 text-[11.5px]' : 'px-5 py-2.5 text-[13.5px]'
          } ${role === r ? 'bg-white text-ink shadow-md' : 'text-white/70'}`}
        >
          {r === 'customer' ? (compact ? 'Customer' : 'I need to move') : compact ? 'Driver' : "I'm a driver"}
        </button>
      ))}
    </div>
  )
}

function Shell() {
  const { role, toast, showToast } = useStore()
  const { user, loading } = useAuth()

  const needAuth = isLive && !loading && !user

  useEffect(() => {
    if (!toast) return
    const t = setTimeout(() => showToast(null), 2600)
    return () => clearTimeout(t)
  }, [toast, showToast])

  return (
    <div className="flex h-full w-full flex-col items-center justify-center gap-3 overflow-hidden bg-[radial-gradient(120%_120%_at_20%_0%,#123a80_0%,#0a2352_45%,#061530_100%)] p-0 sm:flex-row sm:p-6">
      {/* desktop side panel */}
      <div className="mr-14 hidden max-w-sm text-white lg:block">
        <div className="mb-7 flex items-center gap-2.5">
          <div className="flex h-11 w-11 items-center justify-center rounded-2xl bg-white text-[17px] font-black tracking-tighter text-brand-700 shadow-lg">
            M
          </div>
          <div>
            <p className="text-[26px] leading-none font-black tracking-tighter">MOVO</p>
            <p className="text-[12px] font-medium text-white/60">Move anything. Like Uber.</p>
          </div>
        </div>
        <h1 className="text-[34px] leading-[1.1] font-black tracking-tight">
          Furniture, rubble,
          <br />
          hardware — <span className="text-brand-300">on demand.</span>
        </h1>
        <p className="mt-4 text-[15px] leading-relaxed text-white/70">
          Request a bakkie, van or truck. Nearby drivers send their own price. You compare, you
          choose. Exactly how Uber works — just for moving heavy things.
        </p>
        <ul className="mt-7 space-y-3 text-[14px] text-white/80">
          {[
            'Set your own budget — drivers bid against it',
            'Live tracking from pickup to drop-off',
            'Condition photos + secure loading, built in',
            'Ratings, verification and insured moves',
          ].map((t) => (
            <li key={t} className="flex items-start gap-2.5">
              <span className="mt-[7px] h-1.5 w-1.5 shrink-0 rounded-full bg-brand-300" />
              {t}
            </li>
          ))}
        </ul>
        <div className="mt-9">
          <RoleToggle />
        </div>
        <p className="mt-3 text-[12px] text-white/45">
          Switch anytime — the two sides talk to each other.
        </p>
      </div>

      <div className="flex min-h-0 w-full flex-1 flex-col items-center justify-center sm:w-auto sm:flex-none">
        {/* compact header for small screens */}
        <div className="w-full px-4 py-2.5 lg:hidden">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-2 text-white">
              <span className="flex h-7 w-7 items-center justify-center rounded-lg bg-white text-[13px] font-black text-brand-700">
                M
              </span>
              <span className="text-[15px] font-black tracking-tighter">MOVO</span>
            </div>
            <RoleToggle compact />
          </div>
          <p className="mt-1 text-center text-[10.5px] font-medium text-white/45">
           {isLive
              ? 'LIVE — real accounts, real-time bids'
              : 'DEMO — sample data, no sign-in needed'}
          </p>
        </div>

        {/* phone */}
        <div className="phone-shell relative flex min-h-0 w-full flex-1 flex-col overflow-hidden sm:h-[844px] sm:w-[392px] sm:flex-none sm:rounded-[46px] sm:p-2.5 sm:shadow-[0_40px_90px_-20px_rgba(0,0,0,0.65)]">
          <div className="phone-screen relative flex h-full w-full flex-col overflow-hidden bg-white sm:rounded-[34px]">
            <StatusBar dark={false} />
            {needAuth ? (
              <AuthScreen />
            ) : role === 'customer' ? (
              <CustomerApp />
            ) : (
              <DriverApp />
            )}
            <Toast message={toast} />
          </div>
        </div>
      </div>
    </div>
  )
}

export default function App() {
  return (
    <AuthProvider>
      <StoreProvider>
        <Shell />
      </StoreProvider>
    </AuthProvider>
  )
}
