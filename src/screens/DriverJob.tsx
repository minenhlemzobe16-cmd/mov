import { useEffect, useRef, useState } from 'react'
import {
  Camera,
  Check,
  ChevronRight,
  CircleDollarSign,
  MapPin,
  MessageCircle,
  Phone,
  ShieldCheck,
  Truck,
} from 'lucide-react'
import { MapCanvas } from '../components/MapCanvas'
import { Avatar, Badge, Button, Sheet, cn } from '../components/UI'
import { STAGE_INFO } from '../lib/flow'
import { fmtZAR } from '../lib/geo'
import { useStore } from '../store'
import type { BidRequest } from '../lib/types'

const DRIVER_PROGRESS: Record<string, number> = {
  accepted: 0.02,
  enroute: 0.1,
  arrived: 0.16,
  loading: 0.2,
  onway: 0.55,
  arrivedDest: 0.94,
  complete: 1,
}

export function DriverJob({
  request,
  onExit,
}: {
  request: BidRequest | null
  onExit: () => void
}) {
  const { stage, advanceStage, selected, driver, setDriver, showToast } = useStore()
  const [progress, setProgress] = useState(DRIVER_PROGRESS[stage] ?? 0)
  const [checkOpen, setCheckOpen] = useState(false)
  const [photos, setPhotos] = useState<number[]>([])
  const raf = useRef<number | null>(null)

  useEffect(() => {
    if (stage !== 'onway') {
      setProgress(DRIVER_PROGRESS[stage] ?? 0)
      return
    }
    const start = performance.now()
    const from = 0.2
    const to = 0.94
    const duration = 15000
    const tick = (t: number) => {
      const p = Math.min(1, (t - start) / duration)
      setProgress(from + (to - from) * p)
      if (p < 1) raf.current = requestAnimationFrame(tick)
    }
    raf.current = requestAnimationFrame(tick)
    return () => {
      if (raf.current) cancelAnimationFrame(raf.current)
    }
  }, [stage])

  const info = STAGE_INFO[stage]
  const price = request?.agreedPrice ?? selected?.price ?? request?.budget ?? 0
  const payout = Math.round(price * 0.88)

  const advance = (next: typeof stage) => void advanceStage(next)

  const primary: { label: string; action: () => void; icon?: React.ReactNode } = (() => {
    switch (stage) {
      case 'accepted':
        return {
          label: 'Start navigation to pickup',
          action: () => advance('enroute'),
          icon: <MapPin size={16} />,
        }
      case 'enroute':
        return {
          label: "I've arrived at pickup",
          action: () => advance('arrived'),
          icon: <Check size={16} />,
        }
      case 'arrived':
        return {
          label: 'Load & secure items',
          action: () => setCheckOpen(true),
          icon: <Camera size={16} />,
        }
      case 'loading':
        return {
          label: "Load done — let's drive",
          action: () => advance('onway'),
          icon: <Truck size={16} />,
        }
      case 'onway':
        return {
          label: 'Arrived at drop-off',
          action: () => advance('arrivedDest'),
          icon: <MapPin size={16} />,
        }
      case 'arrivedDest':
        return {
          label: 'Unload complete — job done',
          action: () => {
            setDriver({ earningsToday: driver.earningsToday + payout })
            advance('complete')
          },
          icon: <Check size={16} />,
        }
      default:
        return { label: 'Done', action: onExit }
    }
  })()

  return (
    <div className="relative min-h-0 flex-1 overflow-hidden">
      <div className="absolute inset-x-0 top-0 h-[50%]">
        <MapCanvas
          className="h-full w-full"
          pickup={request?.from}
          dropoff={request?.to}
          showDriver
          driverProgress={progress}
        />
        <div className="absolute inset-x-0 top-0 flex items-start justify-between p-3">
          <div className="rounded-full bg-white/95 px-3 py-1.5 text-[12px] font-bold shadow-md backdrop-blur">
            {info.driver} · {info.short}
          </div>
          <Badge tone="mint" className="bg-white/95">
            {stage === 'complete' ? 'Job complete' : 'Active'}
          </Badge>
        </div>
      </div>

      <div className="absolute inset-x-0 bottom-0 flex max-h-[62%] flex-col rounded-t-[28px] bg-white shadow-[0_-14px_40px_-18px_rgba(8,31,65,0.45)]">
        <div className="flex justify-center pt-2.5">
          <div className="h-1 w-10 rounded-full bg-line" />
        </div>

        <div className="min-h-0 flex-1 overflow-y-auto px-5 pt-3 pb-4">
          {stage === 'complete' ? (
            <div className="py-2 text-center">
              <div className="mx-auto flex h-16 w-16 items-center justify-center rounded-full bg-mint/15 text-[#07836f]">
                <CircleDollarSign size={30} />
              </div>
              <h2 className="mt-3 text-[20px] font-black tracking-tight">Payout released</h2>
              <p className="mt-1 text-[13px] text-muted">
                {request?.customer} paid {fmtZAR(price)}. {fmtZAR(payout)} is yours after the 12%
                MOVO fee.
              </p>
              <div className="card-soft mt-4 divide-y divide-line text-left">
                <div className="flex justify-between py-2.5 px-3.5 text-[13px]">
                  <span className="text-muted">Trip fare</span>
                  <span className="font-bold">{fmtZAR(price)}</span>
                </div>
                <div className="flex justify-between py-2.5 px-3.5 text-[13px]">
                  <span className="text-muted">MOVO fee (12%)</span>
                  <span className="font-bold text-coral">−{fmtZAR(price - payout)}</span>
                </div>
                <div className="flex justify-between py-3 px-3.5">
                  <span className="text-[14px] font-black">Your earnings</span>
                  <span className="tnum text-[18px] font-black text-brand-700">
                    {fmtZAR(payout)}
                  </span>
                </div>
              </div>
              <Button full size="lg" className="mt-4" onClick={onExit}>
                Back to requests
              </Button>
            </div>
          ) : (
            <>
              {/* customer */}
              <div className="flex items-center gap-3">
                <Avatar name={request?.customer ?? 'Thabo Nkosi'} size={44} />
                <div className="flex-1">
                  <p className="text-[15px] font-bold">{request?.customer ?? 'Thabo Nkosi'}</p>
                  <p className="text-[12px] text-muted">{info.driver}</p>
                </div>
                <div className="text-right">
                  <p className="tnum text-[17px] leading-none font-black text-brand-700">
                    {fmtZAR(price)}
                  </p>
                  <p className="text-[11px] text-muted">this trip</p>
                </div>
              </div>

              {/* route */}
              <div className="card-soft mt-3 divide-y divide-line">
                <div className="flex items-center gap-3 px-3.5 py-3">
                  <span className="flex h-7 w-7 items-center justify-center rounded-lg bg-brand-50 text-brand-600">
                    <MapPin size={14} />
                  </span>
                  <span className="min-w-0 flex-1 truncate text-[13px] font-semibold">
                    {request?.from.address}
                  </span>
                  <ChevronRight size={15} className="shrink-0 text-slate-300" />
                </div>
                <div className="flex items-center gap-3 px-3.5 py-3">
                  <span className="flex h-7 w-7 items-center justify-center rounded-lg bg-ink text-white">
                    <MapPin size={14} />
                  </span>
                  <span className="min-w-0 flex-1 truncate text-[13px] font-semibold">
                    {request?.to.address}
                  </span>
                  <ChevronRight size={15} className="shrink-0 text-slate-300" />
                </div>
              </div>

              {/* steps */}
              <div className="mt-3 flex items-center gap-1">
                {['Pickup', 'Load', 'Drive', 'Unload'].map((s, i) => {
                  const order = ['accepted', 'arrived', 'onway', 'arrivedDest']
                  const activeIdx = order.indexOf(
                    stage === 'enroute' ? 'accepted' : stage === 'loading' ? 'arrived' : stage,
                  )
                  return (
                    <span key={s} className="flex flex-1 flex-col items-center gap-1">
                      <span
                        className={cn(
                          'h-1.5 w-full rounded-full',
                          i <= activeIdx ? 'bg-brand-600' : 'bg-slate-200',
                        )}
                      />
                      <span
                        className={cn(
                          'text-[10.5px] font-bold',
                          i <= activeIdx ? 'text-brand-700' : 'text-slate-400',
                        )}
                      >
                        {s}
                      </span>
                    </span>
                  )
                })}
              </div>

              {/* items */}
              {request && (
                <div className="mt-3 flex flex-wrap gap-1.5">
                  {request.items.map((i) => (
                    <Badge key={i} tone="neutral">
                      {i}
                    </Badge>
                  ))}
                  <Badge tone="brand">{request.distance.toFixed(1)} km</Badge>
                </div>
              )}

              <Button full size="lg" className="mt-4" onClick={primary.action} icon={primary.icon}>
                {primary.label}
              </Button>

              <div className="mt-2 flex gap-2">
                <Button
                  variant="outline"
                  full
                  onClick={() => showToast(`Calling ${request?.customer ?? 'customer'}…`)}
                  icon={<Phone size={15} />}
                >
                  Call
                </Button>
                <Button
                  variant="outline"
                  full
                  onClick={() => showToast('Message sent')}
                  icon={<MessageCircle size={15} />}
                >
                  Message
                </Button>
              </div>

              <p className="mt-3 flex items-center justify-center gap-1.5 text-[11px] text-muted">
                <ShieldCheck size={12} className="text-brand-600" />
                Load photos protect you against damage claims
              </p>
            </>
          )}
        </div>
      </div>

      {/* condition check sheet */}
      <Sheet open={checkOpen} onClose={() => setCheckOpen(false)} title="Condition check">
        <p className="text-[12.5px] text-muted">
          Take quick photos of the load before you set off. It proves the items were undamaged when
          you received them.
        </p>
        <div className="mt-3 grid grid-cols-3 gap-2">
          {[0, 1, 2].map((i) => (
            <button
              key={i}
              onClick={() => {
                if (!photos.includes(i)) setPhotos([...photos, i])
              }}
              className={cn(
                'flex aspect-[3/4] flex-col items-center justify-center gap-1.5 rounded-2xl border-2 border-dashed text-[11px] font-bold',
                photos.includes(i)
                  ? 'border-brand-500 bg-brand-50 text-brand-700'
                  : 'border-line bg-slate-50 text-slate-400',
              )}
            >
              {photos.includes(i) ? (
                <>
                  <span className="flex h-8 w-8 items-center justify-center rounded-full bg-brand-600 text-white">
                    <Check size={16} strokeWidth={3} />
                  </span>
                  Taken
                </>
              ) : (
                <>
                  <Camera size={20} />
                  Photo {i + 1}
                </>
              )}
            </button>
          ))}
        </div>
        <div className="mt-3 flex flex-wrap gap-1.5">
          {['Sofa', 'Boxes', 'Straps & T-handles', 'No visible damage'].map((t) => (
            <Badge key={t} tone="neutral">
              {t}
            </Badge>
          ))}
        </div>
        <Button
          full
          size="lg"
          className="mt-4"
          disabled={photos.length < 2}
          onClick={() => {
            setCheckOpen(false)
            advance('loading')
            showToast('Load photos saved ✓')
          }}
        >
          {photos.length < 2 ? `Take ${2 - photos.length} more photo(s)` : 'Confirm load & continue'}
        </Button>
      </Sheet>
    </div>
  )
}
