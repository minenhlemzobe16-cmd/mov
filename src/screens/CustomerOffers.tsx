import { useEffect, useMemo, useState } from 'react'
import {
  BadgeCheck,
  ChevronLeft,
  Clock,
  Phone,
  ShieldCheck,
  Star,
  Users,
  X,
} from 'lucide-react'
import { MapCanvas } from '../components/MapCanvas'
import {
  Avatar,
  Badge,
  Button,
  Chip,
  Sheet,
  Stars,
  cn,
} from '../components/UI'
import { MOCK_DRIVERS } from '../lib/data'
import { estimate, fmtZAR } from '../lib/geo'
import { useStore } from '../store'
import type { Quote } from '../lib/types'

type Sort = 'recommended' | 'cheapest' | 'fastest'

export function CustomerOffers() {
  const { request, quotes, addQuote, setCustStep, showToast, acceptQuote, live } =
    useStore()
  const [sort, setSort] = useState<Sort>('recommended')
  const [expanding, setExpanding] = useState(false)
  const [confirming, setConfirming] = useState<Quote | null>(null)
  const [profiling, setProfiling] = useState<Quote | null>(null)

  const est = estimate(request)

  // simulate drivers quoting against the customer's budget
  useEffect(() => {
    if (live) return // real quotes arrive over Supabase Realtime
    if (quotes.length > 0) return
    const spread = [0.92, 1.04, 0.97, 1.12, 0.88]
    const timeouts = MOCK_DRIVERS.slice(0, 3).map((d, i) =>
      setTimeout(
        () => {
          const price = Math.max(
            Math.round((est.total * spread[i]) / 10) * 10,
            Math.round(request.budget * 0.8),
          )
          addQuote({
            id: d.id,
            driverId: d.id,
            name: d.name,
            rating: d.rating,
            trips: d.trips,
            vehicle: d.vehicle,
            plate: d.plate,
            price,
            etaMin: 3 + i * 4,
            badge: d.badge,
            verified: d.verified,
            helpers: i === 0 ? 1 : 0,
          })
        },
        1400 + i * 2600,
      ),
    )
    const expand = setTimeout(() => setExpanding(true), 8000)
    return () => {
      timeouts.forEach(clearTimeout)
      clearTimeout(expand)
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  const sorted = useMemo(() => {
    const list = [...quotes]
    if (sort === 'cheapest') list.sort((a, b) => a.price - b.price)
    else if (sort === 'fastest') list.sort((a, b) => a.etaMin - b.etaMin)
    else list.sort((a, b) => b.rating * 100 + b.trips / 1000 - (a.rating * 100 + a.trips / 1000))
    return list
  }, [quotes, sort])

  const cheapest = quotes.length ? Math.min(...quotes.map((q) => q.price)) : 0
  const fastest = quotes.length ? Math.min(...quotes.map((q) => q.etaMin)) : 0
  const topRated = quotes.length ? Math.max(...quotes.map((q) => q.rating)) : 0

  const confirmBooking = () => {
    if (!confirming) return
    void acceptQuote(confirming)
    setConfirming(null)
  }

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      {/* map */}
      <div className="relative h-[190px] shrink-0 overflow-hidden bg-brand-50">
        <MapCanvas
          className="h-full w-full"
          pickup={request.pickup}
          dropoff={request.dropoff}
          dimmed
        />
        <div className="absolute inset-x-0 top-0 flex items-start justify-between p-3">
          <button
            onClick={() => setCustStep('request')}
            className="press flex h-9 w-9 items-center justify-center rounded-full bg-white text-ink shadow-md"
          >
            <ChevronLeft size={19} />
          </button>
          <button
            onClick={() => {
              setCustStep('home')
              showToast('Request cancelled')
            }}
            className="press flex h-9 w-9 items-center justify-center rounded-full bg-white text-ink shadow-md"
          >
            <X size={18} />
          </button>
        </div>
        <div className="absolute inset-x-0 bottom-0 flex justify-center pb-3">
          <div className="animate-pulse flex items-center gap-2 rounded-full bg-ink/90 px-3.5 py-2 text-[12px] font-bold text-white shadow-lg backdrop-blur">
            <span className="h-2 w-2 animate-ping rounded-full bg-brand-300" />
            {quotes.length === 0
              ? expanding
                ? 'Widening search to 15 km…'
                : 'Finding movers near you…'
              : `${quotes.length} mover${quotes.length > 1 ? 's' : ''} available`}
          </div>
        </div>
      </div>

      <div className="min-h-0 flex-1 overflow-y-auto">
        {/* header */}
        <div className="px-5 pt-4">
          <h1 className="text-[21px] leading-tight font-black tracking-tight">
            {quotes.length === 0 ? 'Getting your quotes' : 'Compare and choose'}
          </h1>
          <p className="mt-1 text-[13px] text-muted">
            {request.pickup.label} → {request.dropoff.label} · {est.distanceKm.toFixed(1)} km
          </p>
          <div className="mt-3 flex items-center gap-2 rounded-2xl bg-brand-50 px-3.5 py-2.5">
            <ShieldCheck size={16} className="shrink-0 text-brand-600" />
            <p className="text-[12.5px] font-semibold text-brand-800">
              Your budget: <span className="font-black">{fmtZAR(request.budget)}</span> ·{' '}
              {quotes.length
                ? `${quotes.filter((q) => q.price <= request.budget).length} within budget`
                : 'drivers will bid against it'}
            </p>
          </div>
        </div>

        {/* sort */}
        <div className="scroll-x no-scrollbar mt-3 px-5">
          <Chip active={sort === 'recommended'} onClick={() => setSort('recommended')}>
            Recommended
          </Chip>
          <Chip active={sort === 'cheapest'} onClick={() => setSort('cheapest')}>
            Cheapest
          </Chip>
          <Chip active={sort === 'fastest'} onClick={() => setSort('fastest')}>
            Fastest
          </Chip>
        </div>

        {/* quotes */}
        <div className="space-y-2.5 px-5 pt-3">
          {quotes.length === 0 &&
            [0, 1].map((i) => (
              <div key={i} className="shimmer rounded-2xl border border-line bg-white p-3.5">
                <div className="flex items-center gap-3">
                  <div className="h-11 w-11 rounded-full bg-slate-100" />
                  <div className="flex-1 space-y-2">
                    <div className="h-3 w-32 rounded-full bg-slate-100" />
                    <div className="h-2.5 w-24 rounded-full bg-slate-100" />
                  </div>
                  <div className="h-5 w-14 rounded-full bg-slate-100" />
                </div>
              </div>
            ))}

          {sorted.map((q) => {
            const over = q.price > request.budget
            const tags = [
              q.price === cheapest && 'Cheapest',
              q.etaMin === fastest && 'Fastest',
              q.rating === topRated && 'Top rated',
            ].filter(Boolean) as string[]
            return (
              <div
                key={q.id}
                className="animate-pop-in card p-3.5"
              >
                <div className="flex items-start gap-3">
                  <Avatar name={q.name} size={46} online />
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center gap-1.5">
                      <p className="truncate text-[14.5px] font-bold text-ink">{q.name}</p>
                      {q.verified && (
                        <BadgeCheck size={15} className="shrink-0 text-brand-600" strokeWidth={2.6} />
                      )}
                    </div>
                    <div className="mt-0.5 flex items-center gap-1.5 text-[12px] text-muted">
                      <span className="flex items-center gap-0.5 font-bold text-ink">
                        <Star size={12} className="fill-amber text-amber" />
                        {q.rating.toFixed(2)}
                      </span>
                      <span>·</span>
                      <span>{q.trips.toLocaleString()} moves</span>
                      {q.helpers ? (
                        <>
                          <span>·</span>
                          <span className="flex items-center gap-0.5 font-semibold text-brand-700">
                            <Users size={11} /> +{q.helpers} helper
                          </span>
                        </>
                      ) : null}
                    </div>
                    <div className="mt-1.5 flex flex-wrap gap-1.5">
                      <Badge tone="neutral">{q.vehicle}</Badge>
                      {q.badge && <Badge tone="mint">{q.badge}</Badge>}
                      {tags.map((t) => (
                        <Badge key={t} tone="brand">
                          {t}
                        </Badge>
                      ))}
                    </div>
                  </div>
                  <div className="shrink-0 text-right">
                    <p className={cn('text-[19px] leading-none font-black', over ? 'text-coral' : 'text-ink')}>
                      {fmtZAR(q.price)}
                    </p>
                    <p className="mt-1 flex items-center justify-end gap-1 text-[11.5px] font-semibold text-muted">
                      <Clock size={11} /> {q.etaMin} min away
                    </p>
                    {over && (
                      <p className="text-[10.5px] font-bold text-coral">
                        +{fmtZAR(q.price - request.budget)} over
                      </p>
                    )}
                  </div>
                </div>

                {q.note && (
                  <p className="mt-2.5 rounded-xl bg-slate-50 px-3 py-2 text-[12px] text-muted">
                    “{q.note}”
                  </p>
                )}

                <div className="mt-3 flex gap-2">
                  <Button
                    variant="outline"
                    size="sm"
                    full
                    onClick={() => setProfiling(q)}
                  >
                    Profile
                  </Button>
                  <Button
                    variant="soft"
                    size="sm"
                    onClick={() => showToast(`Calling ${q.name}…`)}
                    icon={<Phone size={13} />}
                  >
                    Call
                  </Button>
                  <Button size="sm" full onClick={() => setConfirming(q)}>
                    Select
                  </Button>
                </div>
              </div>
            )
          })}

          <div className="h-4" />
        </div>
      </div>

      {/* driver profile sheet */}
      <Sheet open={!!profiling} onClose={() => setProfiling(null)} title="Mover profile">
        {profiling && (
          <div>
            <div className="flex items-center gap-3">
              <Avatar name={profiling.name} size={58} online />
              <div className="min-w-0 flex-1">
                <p className="text-[17px] font-bold">{profiling.name}</p>
                <div className="mt-0.5 flex items-center gap-1.5 text-[12.5px] text-muted">
                  <Stars value={profiling.rating} size={13} />
                  <span className="font-bold text-ink">{profiling.rating.toFixed(2)}</span>
                  <span>· {profiling.trips.toLocaleString()} moves</span>
                </div>
              </div>
            </div>

            <div className="mt-4 grid grid-cols-3 gap-2">
              {[
                ['On-time', '98%'],
                ['Damage-free', '99.4%'],
                ['Response', '~2 min'],
              ].map(([k, v]) => (
                <div key={k} className="rounded-xl bg-brand-50/70 p-2.5 text-center">
                  <p className="tnum text-[15px] font-black text-brand-700">{v}</p>
                  <p className="text-[10.5px] font-semibold text-muted">{k}</p>
                </div>
              ))}
            </div>

            <div className="card-soft mt-3 divide-y divide-line">
              <div className="flex items-center justify-between py-2.5 px-3.5">
                <span className="text-[13px] text-muted">Vehicle</span>
                <span className="text-[13px] font-bold">{profiling.vehicle}</span>
              </div>
              <div className="flex items-center justify-between py-2.5 px-3.5">
                <span className="text-[13px] text-muted">Registration</span>
                <span className="text-[13px] font-bold">{profiling.plate}</span>
              </div>
              <div className="flex items-center justify-between py-2.5 px-3.5">
                <span className="text-[13px] text-muted">ID &amp; background check</span>
                <Badge tone="mint">Verified</Badge>
              </div>
              <div className="flex items-center justify-between py-2.5 px-3.5">
                <span className="text-[13px] text-muted">Cargo insurance</span>
                <Badge tone="mint">Covered</Badge>
              </div>
            </div>

            <p className="mt-4 mb-2 text-[13px] font-bold">Recent reviews</p>
            <div className="space-y-2">
              {[
                ['Nadia K.', 'Moved a 3-seater and fridge, wrapped everything. Arrived early.'],
                ['Deepak P.', 'Careful with the stairs, helped carry up. Great communication.'],
                ['Lerato M.', 'Rubble job, clean and fast. Recommended.'],
              ].map(([who, text]) => (
                <div key={who} className="card-soft p-3">
                  <div className="flex items-center gap-2">
                    <Stars value={5} size={11} />
                    <span className="text-[12px] font-bold">{who}</span>
                  </div>
                  <p className="mt-1 text-[12.5px] text-muted">“{text}”</p>
                </div>
              ))}
            </div>

            <Button full size="lg" className="mt-4" onClick={() => setConfirming(profiling)}>
              Choose {profiling.name.split(' ')[0]} · {fmtZAR(profiling.price)}
            </Button>
          </div>
        )}
      </Sheet>

      {/* confirm sheet */}
      <Sheet open={!!confirming} onClose={() => setConfirming(null)} title="Confirm your mover">
        {confirming && (
          <div>
            <div className="flex items-center gap-3">
              <Avatar name={confirming.name} size={50} online />
              <div>
                <p className="text-[16px] font-bold">{confirming.name}</p>
                <div className="flex items-center gap-1.5 text-[12px] text-muted">
                  <Stars value={confirming.rating} size={12} />
                  <span className="font-bold text-ink">{confirming.rating.toFixed(2)}</span>
                  <span>· {confirming.trips.toLocaleString()} moves</span>
                </div>
              </div>
            </div>

            <div className="card-soft mt-4 divide-y divide-line">
              <div className="flex justify-between py-2.5 text-[13px]">
                <span className="text-muted">Move price</span>
                <span className="font-semibold">{fmtZAR(confirming.price)}</span>
              </div>
              <div className="flex justify-between py-2.5 text-[13px]">
                <span className="text-muted">Service fee</span>
                <span className="font-semibold">Included</span>
              </div>
              <div className="flex justify-between py-2.5 text-[13px]">
                <span className="text-muted">Payment</span>
                <span className="font-semibold capitalize">{request.payment}</span>
              </div>
              <div className="flex justify-between py-3 text-[15px]">
                <span className="font-bold">Total</span>
                <span className="font-black text-brand-700">{fmtZAR(confirming.price)}</span>
              </div>
            </div>

            <Button full size="lg" className="mt-4" onClick={confirmBooking}>
              Book {confirming.name.split(' ')[0]} · {fmtZAR(confirming.price)}
            </Button>
            <p className="mt-2 text-center text-[11.5px] text-muted">
              Free cancellation for 2 minutes after booking
            </p>
          </div>
        )}
      </Sheet>
    </div>
  )
}
