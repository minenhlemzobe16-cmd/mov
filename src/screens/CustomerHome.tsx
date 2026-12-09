import { useState } from 'react'
import {
  Bell,
  ChevronRight,
  Clock,
  Headphones,
  History,
  Home as HomeIcon,
  MessageCircle,
  Plus,
  ShieldCheck,
  Sparkles,
  Star,
  User,
  Wallet,
  Zap,
} from 'lucide-react'
import { BottomNav } from '../components/BottomNav'
import { PlacePicker } from '../components/PlacePicker'
import {
  Avatar,
  Badge,
  Button,
  ItemIcon,
  Row,
  Stars,
} from '../components/UI'
import { RECENT_ACTIVITY } from '../lib/data'
import { estimate, fmtZAR, greeting } from '../lib/geo'
import { useStore } from '../store'
import type { Place } from '../lib/types'

const QUICK_ITEMS = [
  { id: 'sofa', label: 'Sofa', icon: 'sofa' },
  { id: 'fridge', label: 'Fridge', icon: 'fridge' },
  { id: 'rubble', label: 'Rubble', icon: 'rubble' },
  { id: 'boxes', label: 'Boxes', icon: 'boxes' },
  { id: 'mattress', label: 'Mattress', icon: 'bed' },
  { id: 'garden', label: 'Garden waste', icon: 'garden' },
]

export function CustomerHome() {
  const { request, updateRequest, setCustStep, custTab, setCustTab, showToast } = useStore()
  const [picker, setPicker] = useState<'from' | 'to' | null>(null)
  const est = estimate(request)

  const pickQuick = (id: string) => {
    updateRequest({ items: [{ id, qty: 1 }] })
    setCustStep('request')
  }

  if (custTab === 'activity') return <CustomerActivity />
  if (custTab === 'messages') return <CustomerMessages />
  if (custTab === 'account') return <CustomerAccount />

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto bg-gradient-to-b from-brand-50 via-white to-white">
        {/* header */}
        <div className="flex items-center justify-between px-5 pt-1 pb-4">
          <div className="flex items-center gap-2">
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-brand-600 text-[15px] font-black text-white shadow-[0_6px_14px_-6px_rgba(11,95,214,0.9)]">
              M
            </div>
            <span className="text-[19px] font-black tracking-tighter text-ink">MOVO</span>
          </div>
          <div className="flex items-center gap-2">
            <button
              onClick={() => showToast('No new alerts')}
              className="press relative flex h-9 w-9 items-center justify-center rounded-full bg-white text-ink shadow-[0_2px_10px_rgba(8,31,65,0.08)]"
            >
              <Bell size={17} />
              <span className="absolute top-1.5 right-2 h-2 w-2 rounded-full bg-coral" />
            </button>
            <Avatar name="Thabo Nkosi" size={36} />
          </div>
        </div>

        {/* hero */}
        <div className="px-5">
          <h1 className="text-[27px] leading-tight font-black tracking-tight text-ink">
            {greeting()}, Thabo
          </h1>
          <p className="mt-1 text-[14px] text-muted">
            Need a truck? We&apos;ll bring the muscle.
          </p>

          {/* search card */}
          <div className="card mt-4 overflow-hidden p-1.5">
            <button
              onClick={() => setPicker('from')}
              className="press flex w-full items-center gap-3 rounded-2xl px-3 py-2.5 text-left hover:bg-brand-50/60"
            >
              <span className="h-3.5 w-3.5 shrink-0 rounded-[4px] border-[3px] border-brand-600 bg-white" />
              <span className="min-w-0 flex-1">
                <span className="block text-[10.5px] font-bold tracking-[0.12em] text-muted uppercase">
                  Pickup
                </span>
                <span className="block truncate text-[14.5px] font-semibold text-ink">
                  {request.pickup.address}
                </span>
              </span>
            </button>
            <div className="mx-4 h-3 border-l-2 border-dashed border-line" />
            <button
              onClick={() => setPicker('to')}
              className="press flex w-full items-center gap-3 rounded-2xl px-3 py-2.5 text-left hover:bg-brand-50/60"
            >
              <span className="h-3.5 w-3.5 shrink-0 rounded-[4px] bg-ink" />
              <span className="min-w-0 flex-1">
                <span className="block text-[10.5px] font-bold tracking-[0.12em] text-muted uppercase">
                  Drop-off
                </span>
                <span className="block truncate text-[14.5px] font-semibold text-ink">
                  {request.dropoff.address}
                </span>
              </span>
            </button>
          </div>

          <Button
            full
            size="lg"
            className="mt-3"
            onClick={() => setCustStep('request')}
            icon={<Sparkles size={17} />}
          >
            Get mover quotes
          </Button>

          <div className="mt-2.5 flex items-center justify-center gap-1.5 text-[11.5px] font-semibold text-muted">
            <Zap size={12} className="text-amber" />
            Est. {fmtZAR(est.total)} · {est.distanceKm.toFixed(1)} km ·{' '}
            {est.demand === 'high' ? 'high demand' : 'good prices now'}
          </div>

          {/* quick items */}
          <div className="mt-6 mb-2 flex items-center justify-between">
            <h2 className="text-[15px] font-bold tracking-tight">What are you moving?</h2>
            <button
              onClick={() => setCustStep('request')}
              className="press flex items-center gap-0.5 text-[12.5px] font-bold text-brand-600"
            >
              All items <ChevronRight size={14} />
            </button>
          </div>
          <div className="scroll-x no-scrollbar -mx-5 px-5">
            {QUICK_ITEMS.map((q) => (
              <button
                key={q.id}
                onClick={() => pickQuick(q.id)}
                className="press flex w-[86px] shrink-0 flex-col items-center gap-2 rounded-2xl border border-line bg-white py-3 shadow-[0_2px_10px_rgba(8,31,65,0.05)]"
              >
                <span className="flex h-10 w-10 items-center justify-center rounded-xl bg-brand-50 text-brand-600">
                  <ItemIcon icon={q.icon} />
                </span>
                <span className="text-[11.5px] font-bold text-ink-2">{q.label}</span>
              </button>
            ))}
          </div>

          {/* promo */}
          <div className="relative mt-6 overflow-hidden rounded-2xl bg-gradient-to-br from-brand-700 via-brand-600 to-brand-500 p-4 text-white shadow-[0_14px_30px_-16px_rgba(11,95,214,0.9)]">
            <div className="absolute -top-10 -right-6 h-28 w-28 rounded-full bg-white/10" />
            <div className="absolute -right-2 -bottom-8 h-24 w-24 rounded-full bg-white/10" />
            <div className="relative flex items-center gap-4">
              <div className="flex-1">
                <p className="text-[11px] font-bold tracking-[0.12em] text-white/70 uppercase">
                  New here?
                </p>
                <p className="mt-1 text-[19px] leading-tight font-black">
                  R50 off your first move
                </p>
                <p className="mt-1 text-[12.5px] text-white/75">
                  Use code <span className="font-bold">MOVO50</span> at checkout
                </p>
              </div>
              <button
                onClick={() => showToast('MOVO50 applied — R50 off your first move 🎉')}
                className="press rounded-full bg-white px-4 py-2 text-[12.5px] font-bold text-brand-700"
              >
                Apply
              </button>
            </div>
          </div>

          {/* how it works */}
          <h2 className="mt-6 mb-2.5 text-[15px] font-bold tracking-tight">How MOVO works</h2>
          <div className="card-soft space-y-3 p-4">
            {[
              {
                n: 1,
                t: 'Tell us what to move',
                d: 'Pickup, drop-off, items and the size of load.',
              },
              {
                n: 2,
                t: 'Set your budget',
                d: 'Nearby drivers send their own price. Compare and pick.',
              },
              {
                n: 3,
                t: 'Track the load',
                d: 'Live ETA, condition photos, secure loading.',
              },
            ].map((s) => (
              <div key={s.n} className="flex gap-3">
                <span className="flex h-7 w-7 shrink-0 items-center justify-center rounded-full bg-brand-600 text-[12.5px] font-black text-white">
                  {s.n}
                </span>
                <div>
                  <p className="text-[13.5px] font-bold text-ink">{s.t}</p>
                  <p className="text-[12.5px] text-muted">{s.d}</p>
                </div>
              </div>
            ))}
          </div>

          {/* recent */}
          <h2 className="mt-6 mb-2.5 text-[15px] font-bold tracking-tight">Your recent moves</h2>
          <div className="space-y-2">
            {RECENT_ACTIVITY.map((a) => (
              <div key={a.id} className="card-soft flex items-center gap-3 p-3">
                <span className="flex h-10 w-10 items-center justify-center rounded-xl bg-slate-100 text-muted">
                  <History size={17} />
                </span>
                <div className="min-w-0 flex-1">
                  <p className="truncate text-[13.5px] font-bold text-ink">{a.title}</p>
                  <p className="truncate text-[12px] text-muted">{a.subtitle}</p>
                </div>
                <div className="text-right">
                  <p className="tnum text-[13.5px] font-bold text-ink">{fmtZAR(a.amount)}</p>
                  <p className="text-[11px] text-slate-400">{a.when}</p>
                </div>
              </div>
            ))}
          </div>

          <div className="h-6" />
        </div>
      </div>

      <BottomNav
        active="home"
        onChange={setCustTab}
        items={[
          { id: 'home', label: 'Home', icon: <HomeIcon size={19} /> },
          { id: 'activity', label: 'Activity', icon: <Clock size={19} /> },
          { id: 'messages', label: 'Messages', icon: <MessageCircle size={19} />, badge: 2 },
          { id: 'account', label: 'Account', icon: <User size={19} /> },
        ]}
      />

      <PlacePicker
        open={picker === 'from'}
        onClose={() => setPicker(null)}
        title="Where are we picking up?"
        onPick={(p: Place) => updateRequest({ pickup: p })}
      />
      <PlacePicker
        open={picker === 'to'}
        onClose={() => setPicker(null)}
        title="Where are we dropping off?"
        onPick={(p: Place) => updateRequest({ dropoff: p })}
      />
    </div>
  )
}

/* ---------------------------------------------------------------- Activity */

function PageHeader({ title, sub }: { title: string; sub?: string }) {
  return (
    <div className="px-5 pt-1 pb-3">
      <h1 className="text-[25px] leading-tight font-black tracking-tight">{title}</h1>
      {sub && <p className="mt-0.5 text-[13px] text-muted">{sub}</p>}
    </div>
  )
}

export function CustomerActivity() {
  const { setCustTab, setCustStep } = useStore()
  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto">
        <PageHeader title="Activity" sub="Every move you've booked" />
        <div className="space-y-2 px-5">
          {RECENT_ACTIVITY.map((a) => (
            <div key={a.id} className="card-soft p-3.5">
              <div className="flex items-start justify-between">
                <div>
                  <p className="text-[14px] font-bold text-ink">{a.title}</p>
                  <p className="text-[12.5px] text-muted">{a.subtitle}</p>
                </div>
                <p className="tnum text-[14px] font-bold">{fmtZAR(a.amount)}</p>
              </div>
              <div className="mt-2.5 flex items-center justify-between">
                <Badge tone="mint">{a.status}</Badge>
                <span className="text-[12px] text-slate-400">{a.when}</span>
              </div>
            </div>
          ))}
        </div>
        <div className="px-5 pt-5">
          <Button full variant="soft" onClick={() => setCustStep('request')} icon={<Plus size={16} />}>
            Book another move
          </Button>
        </div>
      </div>
      <BottomNav
        active="activity"
        onChange={setCustTab}
        items={[
          { id: 'home', label: 'Home', icon: <HomeIcon size={19} /> },
          { id: 'activity', label: 'Activity', icon: <Clock size={19} /> },
          { id: 'messages', label: 'Messages', icon: <MessageCircle size={19} />, badge: 2 },
          { id: 'account', label: 'Account', icon: <User size={19} /> },
        ]}
      />
    </div>
  )
}

/* ---------------------------------------------------------------- Messages */

export function CustomerMessages() {
  const { setCustTab, showToast } = useStore()
  const threads = [
    {
      name: 'Sipho N.',
      text: 'On my way, 6 minutes out. Ready the sofa?',
      time: '2m',
      unread: true,
    },
    { name: 'MOVO Support', text: 'Your receipt for move #4821 is ready.', time: '1d', unread: false },
    { name: 'Andile M.', text: 'Thanks for the tip, much appreciated 🙏', time: '2d', unread: false },
  ]
  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto">
        <PageHeader title="Messages" sub="Talk to your mover" />
        <div className="space-y-2 px-5">
          {threads.map((t) => (
            <button
              key={t.name}
              onClick={() => showToast(`Opening chat with ${t.name}`)}
              className="press card-soft flex w-full items-center gap-3 p-3 text-left"
            >
              <Avatar name={t.name} size={42} />
              <div className="min-w-0 flex-1">
                <p className="text-[14px] font-bold text-ink">{t.name}</p>
                <p className="truncate text-[12.5px] text-muted">{t.text}</p>
              </div>
              <div className="flex flex-col items-end gap-1">
                <span className="text-[11px] text-slate-400">{t.time}</span>
                {t.unread && <span className="h-2 w-2 rounded-full bg-brand-600" />}
              </div>
            </button>
          ))}
        </div>
      </div>
      <BottomNav
        active="messages"
        onChange={setCustTab}
        items={[
          { id: 'home', label: 'Home', icon: <HomeIcon size={19} /> },
          { id: 'activity', label: 'Activity', icon: <Clock size={19} /> },
          { id: 'messages', label: 'Messages', icon: <MessageCircle size={19} />, badge: 2 },
          { id: 'account', label: 'Account', icon: <User size={19} /> },
        ]}
      />
    </div>
  )
}

/* ----------------------------------------------------------------- Account */

export function CustomerAccount() {
  const { setCustTab, showToast } = useStore()
  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto">
        <PageHeader title="Account" />
        <div className="px-5">
          <div className="card flex items-center gap-3 p-4">
            <Avatar name="Thabo Nkosi" size={52} />
            <div className="flex-1">
              <p className="text-[15.5px] font-bold">Thabo Nkosi</p>
              <p className="text-[12.5px] text-muted">082 555 0198 · Glenwood, Durban</p>
              <div className="mt-1 flex items-center gap-1">
                <Stars value={5} size={13} />
                <span className="text-[12px] font-bold text-ink">5.0</span>
                <span className="text-[11.5px] text-muted">· 11 moves</span>
              </div>
            </div>
          </div>

          <div className="card-soft mt-3 divide-y divide-line">
            <Row label="Payment methods" value="Cash · Card" />
            <Row label="Saved addresses" value="3 places" />
            <Row label="MOVO Pass" value="Not active" />
            <Row label="Refer a friend" value="Earn R50" />
          </div>

          <div className="card-soft mt-3 divide-y divide-line">
            <button
              onClick={() => showToast('Safety centre opened')}
              className="press flex w-full items-center justify-between py-3 text-left"
            >
              <span className="flex items-center gap-2.5 text-[13.5px] font-semibold">
                <ShieldCheck size={17} className="text-brand-600" /> Safety centre
              </span>
              <ChevronRight size={16} className="text-slate-300" />
            </button>
            <button
              onClick={() => showToast('Support chat starting…')}
              className="press flex w-full items-center justify-between py-3 text-left"
            >
              <span className="flex items-center gap-2.5 text-[13.5px] font-semibold">
                <Headphones size={17} className="text-brand-600" /> Support
              </span>
              <ChevronRight size={16} className="text-slate-300" />
            </button>
            <button
              onClick={() => showToast('Coming soon')}
              className="press flex w-full items-center justify-between py-3 text-left"
            >
              <span className="flex items-center gap-2.5 text-[13.5px] font-semibold">
                <Wallet size={17} className="text-brand-600" /> Payment methods
              </span>
              <ChevronRight size={16} className="text-slate-300" />
            </button>
          </div>

          <div className="mt-4 flex items-center justify-center gap-1.5 text-[12px] text-slate-400">
            <Star size={12} className="fill-amber text-amber" />
            MOVO prototype v1.0 · Durban, ZA
          </div>
        </div>
      </div>
      <BottomNav
        active="account"
        onChange={setCustTab}
        items={[
          { id: 'home', label: 'Home', icon: <HomeIcon size={19} /> },
          { id: 'activity', label: 'Activity', icon: <Clock size={19} /> },
          { id: 'messages', label: 'Messages', icon: <MessageCircle size={19} />, badge: 2 },
          { id: 'account', label: 'Account', icon: <User size={19} /> },
        ]}
      />
    </div>
  )
}
