import { useState } from 'react'
import {
  ChevronLeft,
  Clock,
  Info,
  MapPin,
  Star,
  TrendingUp,
  Truck,
  User,
} from 'lucide-react'
import { MapCanvas } from '../components/MapCanvas'
import { Badge, Button, cn } from '../components/UI'
import { fmtZAR } from '../lib/geo'
import { useStore } from '../store'
import type { BidRequest } from '../lib/types'

export function DriverBid({
  request,
  onBack,
  onSend,
}: {
  request: BidRequest
  onBack: () => void
  onSend: (price: number) => void
}) {
  const { driver, addQuote, setBidPrice, setBidSent, showToast, sendBid } = useStore()
  const [price, setPrice] = useState(Math.round(request.budget / 10) * 10)
  const [helpers, setHelpers] = useState(false)
  const [note, setNote] = useState('')

  const marketLow = Math.round((request.budget * 0.85) / 10) * 10
  const marketHigh = Math.round((request.budget * 1.12) / 10) * 10
  const total = price + (helpers ? 120 : 0)

  const quick = [
    { label: 'Market low', value: marketLow },
    { label: 'Match budget', value: Math.round(request.budget / 10) * 10 },
    { label: 'Competitive', value: Math.round((request.budget * 0.95) / 10) * 10 },
    { label: 'Premium', value: Math.round((request.budget * 1.1) / 10) * 10 },
  ]

  const send = () => {
    setBidPrice(total)
    setBidSent(true)
    addQuote({
      id: 'me',
      driverId: 'me',
      name: driver.name,
      rating: driver.rating,
      trips: driver.trips,
      vehicle: driver.vehicle,
      plate: driver.plate,
      price: total,
      etaMin: 4,
      badge: 'Your bid',
      verified: true,
      helpers: helpers ? 1 : 0,
      note: note || undefined,
      isYou: true,
    })
    void sendBid(total, note || undefined, helpers ? 1 : 0, request.id)
    onSend(total)
    showToast('Price sent to the customer')
  }

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="flex items-center gap-3 px-4 pt-1 pb-3">
        <button
          onClick={onBack}
          className="press flex h-9 w-9 items-center justify-center rounded-full bg-slate-100 text-ink"
        >
          <ChevronLeft size={19} />
        </button>
        <h1 className="text-[18px] font-black tracking-tight">Send your price</h1>
      </div>

      <div className="min-h-0 flex-1 overflow-y-auto">
        {/* map */}
        <div className="relative h-[150px] overflow-hidden bg-brand-50">
          <MapCanvas className="h-full w-full" pickup={request.from} dropoff={request.to} />
          <div className="absolute top-3 left-3 rounded-full bg-white/95 px-3 py-1.5 text-[11.5px] font-bold shadow-md backdrop-blur">
            {request.distance.toFixed(1)} km · {request.size} load
          </div>
        </div>

        <div className="px-5">
          {/* route */}
          <div className="card-soft mt-4 p-3.5">
            <div className="flex items-center gap-3">
              <span className="flex h-8 w-8 items-center justify-center rounded-full bg-brand-50 text-brand-600">
                <MapPin size={15} />
              </span>
              <div className="min-w-0 flex-1">
                <p className="truncate text-[13.5px] font-bold">{request.from.address}</p>
                <p className="text-[11.5px] text-muted">Pickup</p>
              </div>
            </div>
            <div className="ml-4 h-4 border-l-2 border-dashed border-line" />
            <div className="flex items-center gap-3">
              <span className="flex h-8 w-8 items-center justify-center rounded-full bg-ink text-white">
                <MapPin size={15} />
              </span>
              <div className="min-w-0 flex-1">
                <p className="truncate text-[13.5px] font-bold">{request.to.address}</p>
                <p className="text-[11.5px] text-muted">Drop-off</p>
              </div>
            </div>
          </div>

          {/* customer + items */}
          <div className="mt-3 flex items-center gap-3">
            <span className="flex h-10 w-10 items-center justify-center rounded-full bg-brand-50 text-brand-600">
              <User size={17} />
            </span>
            <div className="flex-1">
              <p className="text-[13.5px] font-bold">{request.customer}</p>
              <p className="flex items-center gap-1 text-[11.5px] text-muted">
                <Star size={11} className="fill-amber text-amber" />
                {request.customerRating.toFixed(1)} · {request.posted}
              </p>
            </div>
            <div className="flex flex-wrap justify-end gap-1">
              {request.items.map((i) => (
                <Badge key={i} tone="neutral">
                  {i}
                </Badge>
              ))}
            </div>
          </div>

          {/* market */}
          <div className="card mt-4 border border-brand-100 bg-brand-50/60 p-3.5">
            <div className="flex items-center gap-2">
              <TrendingUp size={15} className="text-brand-600" />
              <p className="text-[12.5px] font-bold text-brand-800">Market rate for this trip</p>
            </div>
            <p className="mt-1.5 text-[13px] font-black text-brand-700">
              {fmtZAR(marketLow)} – {fmtZAR(marketHigh)}
            </p>
            <p className="mt-0.5 text-[11.5px] text-brand-700/70">
              Customer's budget: {fmtZAR(request.budget)} · 14 similar jobs today
            </p>
          </div>

          {/* price */}
          <div className="mt-4">
            <p className="mb-2 text-[13.5px] font-bold">Your price</p>
            <div className="relative">
              <span className="absolute top-1/2 left-4 -translate-y-1/2 text-[17px] font-bold text-muted">
                R
              </span>
              <input
                type="number"
                value={price}
                onChange={(e) => setPrice(Math.max(0, Number(e.target.value)))}
                className="input-field tnum !py-3.5 !pl-8 !text-[22px] !font-black"
              />
            </div>
            <div className="mt-2 flex flex-wrap gap-2">
              {quick.map((q) => (
                <button
                  key={q.label}
                  onClick={() => setPrice(q.value)}
                  className={cn(
                    'press rounded-full border px-3 py-1.5 text-[12px] font-bold',
                    price === q.value
                      ? 'border-brand-600 bg-brand-600 text-white'
                      : 'border-line bg-white text-ink-2',
                  )}
                >
                  {q.label} · {fmtZAR(q.value)}
                </button>
              ))}
            </div>
          </div>

          {/* helpers */}
          <button
            onClick={() => setHelpers(!helpers)}
            className={cn(
              'press mt-4 flex w-full items-center gap-3 rounded-2xl border p-3.5 text-left',
              helpers ? 'border-brand-500 bg-brand-50/70' : 'border-line bg-white',
            )}
          >
            <span
              className={cn(
                'flex h-9 w-9 items-center justify-center rounded-xl',
                helpers ? 'bg-brand-600 text-white' : 'bg-slate-100 text-muted',
              )}
            >
              <User size={17} />
            </span>
            <span className="flex-1">
              <span className="block text-[13.5px] font-bold">Bring a helper</span>
              <span className="block text-[11.5px] text-muted">
                Great for heavy items — +R120
              </span>
            </span>
            <span
              className={cn(
                'relative h-6 w-11 rounded-full transition-colors',
                helpers ? 'bg-brand-600' : 'bg-slate-200',
              )}
            >
              <span
                className={cn(
                  'absolute top-0.5 h-5 w-5 rounded-full bg-white shadow transition-all',
                  helpers ? 'left-[22px]' : 'left-0.5',
                )}
              />
            </span>
          </button>

          {/* note */}
          <textarea
            value={note}
            onChange={(e) => setNote(e.target.value)}
            rows={2}
            placeholder="Message to the customer (optional)"
            className="input-field mt-3 resize-none"
          />

          <div className="mt-4 flex items-start gap-2 rounded-xl bg-slate-50 p-3 text-[11.5px] text-muted">
            <Info size={14} className="mt-0.5 shrink-0" />
            <span>
              MOVO takes 12% of the trip price. Fuel is included in your rate. Tips are 100% yours.
            </span>
          </div>

          <div className="h-4" />
        </div>
      </div>

      <div className="safe-b shrink-0 border-t border-line bg-white px-5 pt-3 pb-3">
        <Button full size="lg" onClick={send} icon={<Truck size={16} />}>
          Send price of {fmtZAR(total)}
        </Button>
        <p className="mt-1.5 flex items-center justify-center gap-1 text-[11px] text-muted">
          <Clock size={11} /> The customer usually replies in under 2 minutes
        </p>
      </div>
    </div>
  )
}
