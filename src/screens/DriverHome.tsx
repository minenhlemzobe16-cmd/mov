import { useEffect, useState } from 'react'
import {
  ArrowRight,
  Bell,
  ChevronRight,
  Clock,
  MapPin,
  Star,
  TrendingUp,
  Truck,
  Wallet,
  Zap,
} from 'lucide-react'
import { BottomNav } from '../components/BottomNav'
import { Avatar, Badge, Button, Chip, cn } from '../components/UI'
import { DRIVER_EARNINGS_WEEK, NEARBY_REQUESTS } from '../lib/data'
import { fmtZAR } from '../lib/geo'
import { useStore } from '../store'
import { useAuth } from '../hooks/useAuth'
import { PLACE_BY_LABEL } from './DriverApp'
import type { BidRequest } from '../lib/types'

export function DriverHome({
  liveRequest,
  onOpenBid,
}: {
  liveRequest: BidRequest | null
  onOpenBid: (r: BidRequest) => void
}) {
  const { driver, setDriver, driverTab, setDriverTab, showToast, live } = useStore()
  const { setOnline } = useAuth()
  const [countdown, setCountdown] = useState(30)

  useEffect(() => {
    if (!liveRequest) return
    setCountdown(30)
    const t = setInterval(() => setCountdown((c) => (c > 0 ? c - 1 : 0)), 1000)
    return () => clearInterval(t)
  }, [liveRequest])

  const mockRequests: BidRequest[] = NEARBY_REQUESTS.map((r) => ({
    id: r.id,
    from: PLACE_BY_LABEL[r.from] ?? PLACE_BY_LABEL['Glenwood'],
    to: PLACE_BY_LABEL[r.to] ?? PLACE_BY_LABEL['Westville'],
    items: r.items,
    distance: r.distance,
    budget: r.budget,
    size: r.size,
    posted: r.posted,
    customer: 'MOVO customer',
    customerRating: 4.7 + Math.random() * 0.3,
  }))

  if (driverTab === 'earnings') return <DriverEarnings />
  if (driverTab === 'profile') return <DriverProfile />

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto">
        {/* header */}
        <div className="flex items-center justify-between px-5 pt-1 pb-3">
          <div className="flex items-center gap-3">
            <Avatar name={driver.name} size={44} online={driver.online} />
            <div>
              <p className="text-[15.5px] leading-tight font-bold">{driver.name}</p>
              <p className="text-[11.5px] text-muted">
                {driver.vehicle} · {driver.plate}
              </p>
            </div>
          </div>
          <button
            onClick={() => showToast('No new alerts')}
            className="press relative flex h-9 w-9 items-center justify-center rounded-full bg-slate-100 text-ink"
          >
            <Bell size={16} />
            {liveRequest && (
              <span className="absolute top-1.5 right-2 h-2 w-2 rounded-full bg-coral" />
            )}
          </button>
        </div>

        {/* online toggle */}
        <div className="px-5">
          <div
            className={cn(
              'flex items-center gap-3 rounded-2xl p-3.5 transition-colors',
              driver.online ? 'bg-ink text-white' : 'bg-slate-100 text-ink',
            )}
          >
            <span
              className={cn(
                'flex h-10 w-10 items-center justify-center rounded-xl',
                driver.online ? 'bg-brand-600 text-white' : 'bg-white text-muted',
              )}
            >
              <Truck size={19} />
            </span>
            <div className="flex-1">
              <p className="text-[14px] font-bold">{driver.online ? 'You are online' : 'You are offline'}</p>
              <p className="text-[11.5px] opacity-70">
                {driver.online ? 'Accepting jobs around you' : 'Go online to start earning'}
              </p>
            </div>
            <button
              onClick={() => {
                const next = !driver.online
                setDriver({ online: next })
                if (live) void setOnline(next)
                showToast(next ? 'You are online — go get that R' : 'You are offline')
              }}
              className={cn(
                'relative h-8 w-14 rounded-full transition-colors',
                driver.online ? 'bg-brand-500' : 'bg-slate-300',
              )}
            >
              <span
                className={cn(
                  'absolute top-1 h-6 w-6 rounded-full bg-white shadow transition-all',
                  driver.online ? 'left-7' : 'left-1',
                )}
              />
            </button>
          </div>
        </div>

        {/* earnings */}
        <div className="px-5">
          <div className="card mt-3 overflow-hidden p-4">
            <div className="flex items-start justify-between">
              <div>
                <p className="text-[11px] font-bold tracking-[0.12em] text-muted uppercase">
                  Today's earnings
                </p>
                <p className="tnum mt-0.5 text-[28px] leading-none font-black text-ink">
                  {fmtZAR(driver.earningsToday)}
                </p>
                <p className="mt-1 flex items-center gap-1 text-[11.5px] font-bold text-[#07836f]">
                  <TrendingUp size={12} /> +18% vs last Tuesday
                </p>
              </div>
              <div className="text-right">
                <p className="flex items-center gap-1 text-[13px] font-bold">
                  <Star size={13} className="fill-amber text-amber" />
                  {driver.rating}
                </p>
                <p className="text-[11px] text-muted">{driver.trips.toLocaleString()} moves</p>
              </div>
            </div>
            <div className="mt-3 flex h-[70px] items-stretch gap-1.5">
              {DRIVER_EARNINGS_WEEK.map((d, i) => {
                const max = Math.max(...DRIVER_EARNINGS_WEEK.map((x) => x.amount))
                const h = (d.amount / max) * 100
                const today = i === DRIVER_EARNINGS_WEEK.length - 1
                return (
                  <div key={d.day} className="flex flex-1 flex-col items-center gap-1">
                    <div className="flex w-full flex-1 items-end">
                      <div
                        className={cn(
                          'w-full rounded-t-md',
                          today ? 'bg-brand-600' : 'bg-brand-200',
                        )}
                        style={{ height: `${h}%` }}
                      />
                    </div>
                    <span
                      className={cn(
                        'text-[9.5px] font-bold',
                        today ? 'text-brand-700' : 'text-slate-400',
                      )}
                    >
                      {d.day}
                    </span>
                  </div>
                )
              })}
            </div>
          </div>
        </div>

        {/* live request */}
        {liveRequest && (
          <div className="px-5 pt-4">
            <div className="relative overflow-hidden rounded-2xl bg-gradient-to-br from-brand-700 to-brand-500 p-4 text-white shadow-[0_16px_34px_-20px_rgba(11,95,214,1)]">
              <div className="absolute -top-8 -right-4 h-24 w-24 rounded-full bg-white/10" />
              <div className="relative">
                <div className="flex items-center justify-between">
                  <span className="flex items-center gap-1.5 rounded-full bg-white/20 px-2.5 py-1 text-[10.5px] font-black tracking-[0.1em] uppercase">
                    <Zap size={11} className="fill-amber text-amber" /> New request
                  </span>
                  <span className="tnum flex items-center gap-1 text-[12px] font-bold">
                    <Clock size={12} /> 0:{String(countdown).padStart(2, '0')}
                  </span>
                </div>
                <p className="mt-2.5 text-[17px] leading-tight font-black">
                  {liveRequest.from.label} → {liveRequest.to.label}
                </p>
                <p className="mt-1 text-[12.5px] text-white/80">
                  {liveRequest.distance.toFixed(1)} km · {liveRequest.size} load ·{' '}
                  {liveRequest.items.join(', ')}
                </p>
                <div className="mt-3 flex items-center gap-2">
                  <span className="rounded-xl bg-white/15 px-3 py-2 text-[13px] font-bold">
                    Budget {fmtZAR(liveRequest.budget)}
                  </span>
                  <Button
                    size="sm"
                    className="ml-auto !bg-none !bg-white !text-brand-700 !shadow-none"
                    onClick={() => onOpenBid(liveRequest)}
                    icon={<ArrowRight size={14} />}
                  >
                    Send price
                  </Button>
                </div>
              </div>
            </div>
          </div>
        )}

        {/* nearby */}
        <div className="px-5 pt-5">
          <div className="mb-2 flex items-center justify-between">
            <h2 className="text-[15px] font-bold tracking-tight">Requests near you</h2>
            <Chip icon={<MapPin size={12} />}>15 km radius</Chip>
          </div>
          <div className="space-y-2">
            {mockRequests.map((r) => (
              <button
                key={r.id}
                onClick={() => onOpenBid(r)}
                className="press card-soft flex w-full items-center gap-3 p-3 text-left"
              >
                <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl bg-brand-50 text-brand-600">
                  <Truck size={19} />
                </span>
                <div className="min-w-0 flex-1">
                  <p className="truncate text-[13.5px] font-bold">
                    {r.from.label} → {r.to.label}
                  </p>
                  <p className="truncate text-[11.5px] text-muted">
                    {r.distance.toFixed(1)} km · {r.items.join(', ')}
                  </p>
                  <div className="mt-1 flex items-center gap-1.5">
                    <Badge tone="neutral">{r.size}</Badge>
                    <span className="text-[10.5px] text-slate-400">{r.posted}</span>
                  </div>
                </div>
                <div className="shrink-0 text-right">
                  <p className="text-[13px] font-black text-brand-700">~{fmtZAR(r.budget)}</p>
                  <ChevronRight size={15} className="mt-1 ml-auto text-slate-300" />
                </div>
              </button>
            ))}
          </div>

          <div className="card-soft mt-4 flex items-center gap-3 p-3.5">
            <span className="flex h-10 w-10 items-center justify-center rounded-xl bg-mint/15 text-[#07836f]">
              <Wallet size={18} />
            </span>
            <div className="flex-1">
              <p className="text-[13px] font-bold">Payouts every Friday</p>
              <p className="text-[11.5px] text-muted">FNB •••• 4471 · instant payout available</p>
            </div>
            <ChevronRight size={16} className="text-slate-300" />
          </div>

          <div className="h-5" />
        </div>
      </div>

      <BottomNav
        active="home"
        onChange={setDriverTab}
        items={[
          { id: 'home', label: 'Requests', icon: <Truck size={19} />, badge: liveRequest ? 1 : 0 },
          { id: 'earnings', label: 'Earnings', icon: <Wallet size={19} /> },
          { id: 'profile', label: 'Profile', icon: <Avatar name={driver.name} size={19} /> },
        ]}
      />
    </div>
  )
}

/* --------------------------------------------------------------- Earnings */

function DriverEarnings() {
  const { driver, setDriverTab, showToast } = useStore()
  const max = Math.max(...DRIVER_EARNINGS_WEEK.map((d) => d.amount))
  const week = DRIVER_EARNINGS_WEEK.reduce((s, d) => s + d.amount, 0)

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto px-5">
        <h1 className="pt-1 pb-3 text-[25px] leading-tight font-black tracking-tight">Earnings</h1>

        <div className="card overflow-hidden">
          <div className="bg-gradient-to-br from-brand-700 to-brand-500 p-5 text-white">
            <p className="text-[11px] font-bold tracking-[0.12em] text-white/70 uppercase">
              This week
            </p>
            <p className="tnum mt-1 text-[34px] leading-none font-black">{fmtZAR(week)}</p>
            <p className="mt-2 flex items-center gap-1 text-[12px] font-bold text-mint">
              <TrendingUp size={13} /> 14% more than last week
            </p>
          </div>
          <div className="flex items-center justify-between p-4">
            <div>
              <p className="text-[11.5px] text-muted">Available now</p>
              <p className="tnum text-[20px] font-black">{fmtZAR(driver.earningsToday)}</p>
            </div>
            <Button size="sm" onClick={() => showToast('Instant payout on its way!')}>
              Cash out
            </Button>
          </div>
        </div>

        <h2 className="mt-5 mb-2 text-[15px] font-bold tracking-tight">Last 7 days</h2>
        <div className="card-soft p-4">
          {DRIVER_EARNINGS_WEEK.map((d) => (
            <div key={d.day} className="flex items-center gap-3 py-1.5">
              <span className="w-9 text-[12px] font-bold text-muted">{d.day}</span>
              <div className="h-2.5 flex-1 overflow-hidden rounded-full bg-slate-100">
                <div
                  className="h-full rounded-full bg-brand-500"
                  style={{ width: `${(d.amount / max) * 100}%` }}
                />
              </div>
              <span className="tnum w-16 text-right text-[12.5px] font-bold">
                {fmtZAR(d.amount)}
              </span>
            </div>
          ))}
        </div>

        <h2 className="mt-5 mb-2 text-[15px] font-bold tracking-tight">Recent payouts</h2>
        <div className="card-soft divide-y divide-line">
          {[
            ['Move #4821 · Glenwood → Westville', 'Fri 12 Nov', 620],
            ['Move #4790 · Umhlanga → Pinetown', 'Thu 11 Nov', 1450],
            ['Move #4755 · Berea → Umgeni', 'Wed 10 Nov', 980],
          ].map(([title, when, amount]) => (
            <div key={String(title)} className="flex items-center justify-between py-3 px-3.5">
              <div className="min-w-0">
                <p className="truncate text-[13px] font-bold">{title}</p>
                <p className="text-[11.5px] text-muted">{when}</p>
              </div>
              <span className="tnum text-[13.5px] font-black text-[#07836f]">
                +{fmtZAR(Number(amount))}
              </span>
            </div>
          ))}
        </div>
        <div className="h-5" />
      </div>
      <BottomNav
        active="earnings"
        onChange={setDriverTab}
        items={[
          { id: 'home', label: 'Requests', icon: <Truck size={19} /> },
          { id: 'earnings', label: 'Earnings', icon: <Wallet size={19} /> },
          { id: 'profile', label: 'Profile', icon: <Avatar name={driver.name} size={19} /> },
        ]}
      />
    </div>
  )
}

/* ---------------------------------------------------------------- Profile */

function DriverProfile() {
  const { driver, setDriverTab, showToast } = useStore()
  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto px-5">
        <h1 className="pt-1 pb-3 text-[25px] leading-tight font-black tracking-tight">Profile</h1>
        <div className="card flex items-center gap-3 p-4">
          <Avatar name={driver.name} size={54} online={driver.online} />
          <div className="flex-1">
            <p className="text-[16px] font-bold">{driver.name}</p>
            <p className="text-[12.5px] text-muted">
              {driver.vehicle} · {driver.plate}
            </p>
            <p className="mt-1 flex items-center gap-1 text-[12px] font-bold">
              <Star size={12} className="fill-amber text-amber" />
              {driver.rating} · {driver.trips.toLocaleString()} moves
            </p>
          </div>
        </div>

        <div className="card-soft mt-3 divide-y divide-line">
          {[
            ['Background check', 'Verified'],
            ['Driver licence', 'Verified'],
            ['Cargo insurance', 'Valid to Mar 2027'],
            ['Load securing course', 'Completed'],
          ].map(([label, value]) => (
            <div key={label} className="flex items-center justify-between py-3 px-3.5">
              <span className="text-[13px] font-semibold">{label}</span>
              <Badge tone="mint">{value}</Badge>
            </div>
          ))}
        </div>

        <div className="card-soft mt-3 divide-y divide-line">
          {['Payout settings', 'Vehicle documents', 'Notification preferences', 'Help & support'].map(
            (label) => (
              <button
                key={label}
                onClick={() => showToast(`${label} opened`)}
                className="press flex w-full items-center justify-between py-3.5 px-3.5 text-left"
              >
                <span className="text-[13px] font-semibold">{label}</span>
                <ChevronRight size={16} className="text-slate-300" />
              </button>
            ),
          )}
        </div>

        <Button
          full
          variant="outline"
          className="mt-4"
          onClick={() => showToast('Signed out')}
        >
          Sign out
        </Button>
        <div className="h-5" />
      </div>
      <BottomNav
        active="profile"
        onChange={setDriverTab}
        items={[
          { id: 'home', label: 'Requests', icon: <Truck size={19} /> },
          { id: 'earnings', label: 'Earnings', icon: <Wallet size={19} /> },
          { id: 'profile', label: 'Profile', icon: <Avatar name={driver.name} size={19} /> },
        ]}
      />
    </div>
  )
}
