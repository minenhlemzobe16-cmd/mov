import { useEffect, useRef, useState } from 'react'
import {
  Check,
  ChevronRight,
  MapPin,
  MessageCircle,
  Navigation,
  Phone,
  Share2,
  ShieldAlert,
  Star,
} from 'lucide-react'
import { MapCanvas } from '../components/MapCanvas'
import { Avatar, Badge, Button, cn } from '../components/UI'
import { STAGE_INFO, STAGE_ORDER, nextStage, stageIndex } from '../lib/flow'
import { estimate, fmtZAR } from '../lib/geo'
import { useStore } from '../store'

export function CustomerTracking() {
  const { request, selected, stage, setStage, setCustStep, showToast } = useStore()
  const [progress, setProgress] = useState(STAGE_INFO[stage].progress)
  const raf = useRef<number | null>(null)
  const stageRef = useRef(stage)
  useEffect(() => {
    stageRef.current = stage
  }, [stage])

  // auto-advance the trip like a live feed (the driver may also push it forward)
  useEffect(() => {
    const timers: ReturnType<typeof setTimeout>[] = []
    const delays = [4000, 6000, 5000, 6000, 8000, 7000]
    let acc = 0
    delays.forEach((d) => {
      acc += d
      timers.push(setTimeout(() => setStage(nextStage(stageRef.current)), acc))
    })
    return () => timers.forEach(clearTimeout)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  // animate the driver along the route during the drive
  useEffect(() => {
    if (stage !== 'onway') {
      setProgress(STAGE_INFO[stage].progress)
      return
    }
    const start = performance.now()
    const from = 0.22
    const to = 0.94
    const duration = 16000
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

  useEffect(() => {
    if (stage === 'complete') {
      const t = setTimeout(() => setCustStep('complete'), 1600)
      return () => clearTimeout(t)
    }
  }, [stage, setCustStep])

  const est = estimate(request)
  const driver = selected ?? {
    id: 'd1',
    driverId: 'd1',
    name: 'Sipho N.',
    rating: 4.94,
    trips: 1240,
    vehicle: '8m truck',
    plate: 'CA 482 921',
    price: est.total,
    etaMin: 4,
  }

  const info = STAGE_INFO[stage]
  const etaMin =
    stage === 'onway'
      ? Math.max(2, Math.round((1 - progress) * 22))
      : stage === 'arrived'
        ? 1
        : stage === 'loading'
          ? 4
          : stage === 'enroute'
            ? 7
            : stage === 'accepted'
              ? 11
              : 0

  return (
    <div className="relative min-h-0 flex-1 overflow-hidden">
      {/* map */}
      <div className="absolute inset-x-0 top-0 h-[52%]">
        <MapCanvas
          className="h-full w-full"
          pickup={request.pickup}
          dropoff={request.dropoff}
          showDriver={stage !== 'complete'}
          driverProgress={progress}
        />
        <div className="absolute inset-x-0 top-0 flex items-start justify-between p-3">
          <div className="rounded-full bg-white/95 px-3 py-1.5 text-[12px] font-bold text-ink shadow-md backdrop-blur">
            {request.pickup.label} → {request.dropoff.label}
          </div>
          <button
            onClick={() => showToast('Trip link copied — share it with a friend')}
            className="press flex h-9 w-9 items-center justify-center rounded-full bg-white text-ink shadow-md"
          >
            <Share2 size={16} />
          </button>
        </div>
      </div>

      {/* sheet */}
      <div className="absolute inset-x-0 bottom-0 flex max-h-[58%] flex-col rounded-t-[28px] bg-white shadow-[0_-14px_40px_-18px_rgba(8,31,65,0.45)]">
        <div className="flex justify-center pt-2.5">
          <div className="h-1 w-10 rounded-full bg-line" />
        </div>

        <div className="min-h-0 flex-1 overflow-y-auto px-5 pt-3 pb-4">
          {/* status */}
          <div className="flex items-start gap-3">
            <Avatar name={driver.name} size={50} online />
            <div className="min-w-0 flex-1">
              <p className="text-[17px] leading-tight font-black tracking-tight">
                {driver.name} <span className="font-bold text-ink-2">{info.customer}</span>
              </p>
              <div className="mt-1 flex flex-wrap items-center gap-2 text-[12px] text-muted">
                <span className="flex items-center gap-1 font-bold text-ink">
                  <Star size={12} className="fill-amber text-amber" />
                  {driver.rating.toFixed(2)}
                </span>
                <span>·</span>
                <span>{driver.vehicle}</span>
                <span>·</span>
                <span className="font-bold text-brand-700">{driver.plate}</span>
              </div>
            </div>
            <div className="shrink-0 text-right">
              <p className="tnum text-[17px] leading-none font-black text-brand-700">
                {etaMin} min
              </p>
              <p className="mt-1 text-[11px] text-muted">away</p>
            </div>
          </div>

          {/* progress bar */}
          <div className="mt-4 flex items-center gap-1">
            {STAGE_ORDER.slice(0, 6).map((s, i) => (
              <span
                key={s}
                className={cn(
                  'h-1.5 flex-1 rounded-full transition-colors duration-500',
                  i <= stageIndex(stage) ? 'bg-brand-600' : 'bg-slate-200',
                )}
              />
            ))}
          </div>

          {/* timeline */}
          <div className="mt-3.5">
            {STAGE_ORDER.slice(0, 6).map((s, i) => {
              const done = i < stageIndex(stage)
              const active = i === stageIndex(stage)
              return (
                <div key={s} className="flex gap-3">
                  <div className="flex flex-col items-center">
                    <span
                      className={cn(
                        'flex h-[18px] w-[18px] items-center justify-center rounded-full border-2 transition-colors',
                        done
                          ? 'border-brand-600 bg-brand-600'
                          : active
                            ? 'border-brand-600 bg-white'
                            : 'border-slate-200 bg-white',
                      )}
                    >
                      {done && <Check size={10} strokeWidth={4} className="text-white" />}
                      {active && <span className="h-1.5 w-1.5 rounded-full bg-brand-600" />}
                    </span>
                    {i < 5 && (
                      <span
                        className={cn(
                          'my-0.5 h-4 w-0.5 rounded-full',
                          done ? 'bg-brand-300' : 'bg-slate-200',
                        )}
                      />
                    )}
                  </div>
                  <div className="pb-1.5">
                    <p
                      className={cn(
                        'text-[12.5px] leading-tight',
                        active ? 'font-bold text-ink' : 'text-muted',
                      )}
                    >
                      {STAGE_INFO[s].short}
                    </p>
                    {active && (
                      <p className="text-[11px] text-brand-600">
                        {s === 'onway' ? 'ETA updating live' : 'Now'}
                      </p>
                    )}
                  </div>
                </div>
              )
            })}
          </div>

          {/* trip summary */}
          <div className="card-soft mt-2 divide-y divide-line">
            <div className="flex items-center justify-between py-2.5">
              <span className="flex items-center gap-2 text-[12.5px] text-muted">
                <MapPin size={14} /> {request.pickup.label}
              </span>
              <ChevronRight size={15} className="text-slate-300" />
              <span className="flex items-center gap-2 text-[12.5px] font-semibold">
                <Navigation size={14} className="text-brand-600" /> {request.dropoff.label}
              </span>
            </div>
            <div className="flex items-center justify-between py-2.5">
              <span className="text-[12.5px] text-muted">Agreed price</span>
              <span className="tnum text-[13.5px] font-black text-ink">{fmtZAR(driver.price)}</span>
            </div>
            <div className="flex items-center justify-between py-2.5">
              <span className="text-[12.5px] text-muted">Payment</span>
              <span className="text-[13px] font-bold capitalize text-ink">{request.payment}</span>
            </div>
          </div>

          {/* actions */}
          <div className="mt-3 flex gap-2">
            <Button
              variant="outline"
              full
              onClick={() => showToast(`Calling ${driver.name}…`)}
              icon={<Phone size={15} />}
            >
              Call
            </Button>
            <Button
              variant="outline"
              full
              onClick={() => showToast(`Message sent to ${driver.name}`)}
              icon={<MessageCircle size={15} />}
            >
              Message
            </Button>
            <Button
              variant="danger"
              onClick={() => showToast('Emergency services contacted')}
              icon={<ShieldAlert size={15} />}
            >
              SOS
            </Button>
          </div>

          <div className="mt-3 flex items-center justify-center gap-2 text-[11px] text-slate-400">
            <Badge tone="mint">Insured move</Badge>
            <span>Every MOVO trip is covered up to R50 000</span>
          </div>
        </div>
      </div>
    </div>
  )
}

