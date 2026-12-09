import { useMemo, useState } from 'react'
import { Check, ChevronRight, Home, Receipt, Share2, Star } from 'lucide-react'
import { Avatar, Badge, Button, Row, Stars, cn } from '../components/UI'
import { estimate, fmtZAR } from '../lib/geo'
import { useStore } from '../store'

const TIPS = [0, 50, 100, 150]

export function CustomerComplete() {
  const { request, selected, rating, setRating, tip, setTip, setCustStep, resetTrip, showToast, rateDriver } =
    useStore()
  const [rated, setRated] = useState(false)
  const receiptNo = useMemo(() => `#${Math.floor(Math.random() * 9000 + 1000)}`, [])
  const est = estimate(request)
  const price = selected?.price ?? est.total
  const total = price + tip

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto px-5">
        {/* success */}
        <div className="flex flex-col items-center pt-6 text-center">
          <div className="relative flex h-20 w-20 items-center justify-center rounded-full bg-brand-50">
            <span className="absolute inset-0 animate-pulse-ring rounded-full bg-brand-200/60" />
            <span className="flex h-14 w-14 items-center justify-center rounded-full bg-brand-600 text-white shadow-[0_12px_26px_-12px_rgba(11,95,214,1)]">
              <Check size={30} strokeWidth={3} />
            </span>
          </div>
          <h1 className="mt-4 text-[25px] font-black tracking-tight">Move complete 🎉</h1>
          <p className="mt-1 text-[13.5px] text-muted">
            {request.pickup.label} → {request.dropoff.label} · {est.distanceKm.toFixed(1)} km
          </p>
        </div>

        {/* driver + rating */}
        <div className="card mt-5 p-4">
          <div className="flex items-center gap-3">
            <Avatar name={selected?.name ?? 'Sipho N.'} size={48} />
            <div className="flex-1">
              <p className="text-[15px] font-bold">{selected?.name ?? 'Sipho N.'}</p>
              <p className="text-[12px] text-muted">
                {selected?.vehicle ?? '8m truck'} · {selected?.plate ?? 'CA 482 921'}
              </p>
            </div>
            <Badge tone="mint">Verified</Badge>
          </div>

          <div className="mt-4 border-t border-line pt-4 text-center">
            <p className="text-[13px] font-bold text-ink">How was your move?</p>
            <div className="mt-2 flex justify-center">
              <Stars
                value={rating}
                size={30}
                onChange={(v) => {
                  setRating(v)
                  setRated(true)
                  void rateDriver(v)
                }}
              />
            </div>
            <p className="mt-1.5 text-[12px] text-muted">
              {rated
                ? 'Thanks! Your rating helps keep MOVO safe.'
                : 'Tap to rate your mover'}
            </p>
          </div>
        </div>

        {/* tip */}
        <div className="card mt-3 p-4">
          <div className="flex items-center justify-between">
            <p className="text-[13.5px] font-bold">Add a tip</p>
            <p className="text-[11.5px] text-muted">100% goes to the driver</p>
          </div>
          <div className="mt-2.5 flex gap-2">
            {TIPS.map((t) => (
              <button
                key={t}
                onClick={() => setTip(t)}
                className={cn(
                  'press flex-1 rounded-xl border py-2.5 text-[13px] font-bold',
                  tip === t
                    ? 'border-brand-600 bg-brand-600 text-white'
                    : 'border-line bg-white text-ink-2',
                )}
              >
                {t === 0 ? 'No tip' : fmtZAR(t)}
              </button>
            ))}
          </div>
        </div>

        {/* receipt */}
        <div className="card-soft mt-3 divide-y divide-line">
          <div className="flex items-center gap-2 px-3.5 pt-3 pb-1.5">
            <Receipt size={15} className="text-brand-600" />
            <p className="text-[13px] font-bold">Receipt</p>
            <span className="ml-auto text-[11.5px] text-muted">{receiptNo}</span>
          </div>
          <Row label="Move price" value={fmtZAR(price)} />
          <Row label="Extras" value={fmtZAR(est.extras)} />
          <Row label="Service fee" value="Included" />
          <Row label="Driver tip" value={fmtZAR(tip)} />
          <div className="px-3.5 py-3">
            <div className="flex items-center justify-between">
              <span className="text-[15px] font-black">Total</span>
              <span className="tnum text-[19px] font-black text-brand-700">{fmtZAR(total)}</span>
            </div>
            <p className="mt-1 text-right text-[11px] text-muted capitalize">
              Paid by {request.payment}
            </p>
          </div>
        </div>

        <div className="mt-3 grid grid-cols-2 gap-2">
          <Button variant="outline" onClick={() => showToast('Receipt shared')} icon={<Share2 size={15} />}>
            Share
          </Button>
          <Button variant="outline" onClick={() => showToast('Invoice downloading…')} icon={<Receipt size={15} />}>
            Invoice
          </Button>
        </div>

        <div className="mt-4 space-y-2">
          <Button
            full
            size="lg"
            onClick={() => {
              resetTrip()
              setCustStep('home')
            }}
            icon={<Home size={16} />}
          >
            Back to home
          </Button>
          <button
            onClick={() => showToast('We will find you a new mover in seconds')}
            className="press flex w-full items-center justify-center gap-1 py-1 text-[13px] font-bold text-brand-600"
          >
            Book another move <ChevronRight size={14} />
          </button>
        </div>

        <div className="mt-6 flex items-center justify-center gap-1.5 text-[11.5px] text-slate-400">
          <Star size={12} className="fill-amber text-amber" /> MOVO · Move anything, like Uber
        </div>
        <div className="h-5" />
      </div>
    </div>
  )
}
