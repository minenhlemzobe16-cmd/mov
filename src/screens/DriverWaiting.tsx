import { useEffect, useState } from 'react'
import { Clock, Hourglass, MapPin, Phone, X } from 'lucide-react'
import { Button, cn } from '../components/UI'
import { fmtZAR } from '../lib/geo'
import { useStore } from '../store'
import type { BidRequest } from '../lib/types'

export function DriverWaiting({
  request,
  onCancel,
  onAccepted,
}: {
  request: BidRequest
  onCancel: () => void
  onAccepted: () => void
}) {
  const { bidPrice, bidSent, selectQuote, setStage, driver, showToast } = useStore()
  const [secs, setSecs] = useState(0)

  useEffect(() => {
    const t = setInterval(() => setSecs((s) => s + 1), 1000)
    return () => clearInterval(t)
  }, [])

  const simulateAccept = () => {
    selectQuote({
      id: 'me',
      driverId: 'me',
      name: driver.name,
      rating: driver.rating,
      trips: driver.trips,
      vehicle: driver.vehicle,
      plate: driver.plate,
      price: bidPrice ?? request.budget,
      etaMin: 4,
      badge: 'Your bid',
      verified: true,
      isYou: true,
    })
    setStage('accepted')
    onAccepted()
    showToast('Customer accepted your price 🎉 Head to pickup')
  }

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="flex items-center justify-between px-4 pt-1 pb-3">
        <button
          onClick={onCancel}
          className="press flex h-9 w-9 items-center justify-center rounded-full bg-slate-100 text-ink"
        >
          <X size={18} />
        </button>
        <h1 className="text-[17px] font-black tracking-tight">Price sent</h1>
        <span className="w-9" />
      </div>

      <div className="min-h-0 flex-1 overflow-y-auto px-5">
        <div className="flex flex-col items-center pt-8 text-center">
          <div className="relative flex h-24 w-24 items-center justify-center">
            <span className="absolute inset-0 animate-pulse-ring rounded-full bg-brand-200/70" />
            <span className="flex h-16 w-16 items-center justify-center rounded-full bg-brand-600 text-white shadow-[0_14px_30px_-14px_rgba(11,95,214,1)]">
              <Hourglass size={28} />
            </span>
          </div>
          <h2 className="mt-5 text-[21px] font-black tracking-tight">
            Waiting for the customer
          </h2>
          <p className="mt-1.5 max-w-[260px] text-[13px] text-muted">
            Your price of{' '}
            <span className="font-black text-ink">{fmtZAR(bidPrice ?? request.budget)}</span> is with{' '}
            {request.customer}. We&apos;ll let you know the moment they accept.
          </p>
          <div className="mt-3 flex items-center gap-1.5 rounded-full bg-slate-100 px-3 py-1.5 text-[12px] font-bold text-muted">
            <Clock size={12} /> Waiting {Math.floor(secs / 60)}:{String(secs % 60).padStart(2, '0')}
          </div>
        </div>

        <div className="card-soft mt-8 divide-y divide-line">
          <div className="flex items-center justify-between py-3 px-3.5">
            <span className="text-[12.5px] text-muted">Pickup</span>
            <span className="max-w-[60%] truncate text-[13px] font-bold">
              {request.from.address}
            </span>
          </div>
          <div className="flex items-center justify-between py-3 px-3.5">
            <span className="text-[12.5px] text-muted">Drop-off</span>
            <span className="max-w-[60%] truncate text-[13px] font-bold">
              {request.to.address}
            </span>
          </div>
          <div className="flex items-center justify-between py-3 px-3.5">
            <span className="text-[12.5px] text-muted">Distance</span>
            <span className="text-[13px] font-bold">{request.distance.toFixed(1)} km</span>
          </div>
          <div className="flex items-center justify-between py-3 px-3.5">
            <span className="text-[12.5px] text-muted">Your price</span>
            <span className="text-[15px] font-black text-brand-700">
              {fmtZAR(bidPrice ?? request.budget)}
            </span>
          </div>
        </div>

        <div className="mt-4 rounded-2xl border border-dashed border-brand-200 bg-brand-50/50 p-3.5">
          <p className="text-[11px] font-bold tracking-[0.12em] text-brand-600 uppercase">
            Demo control
          </p>
          <p className="mt-1 text-[12px] text-muted">
            In the live app the customer decides. Here you can simulate their answer.
          </p>
          <Button
            full
            size="sm"
            className="mt-2.5"
            variant={bidSent ? 'primary' : 'outline'}
            onClick={simulateAccept}
          >
            Simulate customer accepting
          </Button>
        </div>

        <div className="h-5" />
      </div>

      <div className="safe-b shrink-0 border-t border-line bg-white px-5 pt-3 pb-3">
        <Button full variant="outline" onClick={onCancel}>
          Cancel price
        </Button>
        <button
          onClick={() => showToast(`Calling ${request.customer}…`)}
          className={cn(
            'press mt-2 flex w-full items-center justify-center gap-2 py-2 text-[13px] font-bold text-brand-600',
          )}
        >
          <Phone size={14} /> Call customer
        </button>
        <p className="mt-1 flex items-center justify-center gap-1 text-[11px] text-muted">
          <MapPin size={11} /> {request.from.label} → {request.to.label}
        </p>
      </div>
    </div>
  )
}
