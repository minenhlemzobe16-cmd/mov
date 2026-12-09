import { useEffect, useState } from 'react'
import {
  ArrowRightLeft,
  Camera,
  Check,
  ChevronLeft,
  Navigation,
  PenLine,
  SlidersHorizontal,
  Sparkles,
  TrendingUp,
} from 'lucide-react'
import { PlacePicker } from '../components/PlacePicker'
import {
  Badge,
  Button,
  ItemIcon,
  Segmented,
  Stepper,
  VehicleGlyph,
  cn,
} from '../components/UI'
import { EXTRAS, ITEMS, VEHICLES } from '../lib/data'
import { estimate, fmtZAR, itemSummary } from '../lib/geo'
import { useStore } from '../store'
import type { Place } from '../lib/types'

export function CustomerRequest() {
  const { request, updateRequest, setCustStep, showToast, submitRequest } = useStore()
  const [picker, setPicker] = useState<'from' | 'to' | null>(null)
  const [budgetTouched, setBudgetTouched] = useState(false)

  const est = estimate(request)

  useEffect(() => {
    if (!budgetTouched) updateRequest({ budget: Math.round(est.total / 10) * 10 })
  }, [est.total, budgetTouched, updateRequest])

  const setItemQty = (id: string, qty: number) => {
    const items = request.items.filter((i) => i.id !== id)
    if (qty > 0) items.push({ id, qty })
    updateRequest({ items })
  }

  const qtyOf = (id: string) => request.items.find((i) => i.id === id)?.qty ?? 0

  const priceForVehicle = (vehicleId: string) => estimate({ ...request, vehicleId }).total

  const toggleExtra = (id: string) => {
    const has = request.extras.includes(id)
    updateRequest({
      extras: has ? request.extras.filter((e) => e !== id) : [...request.extras, id],
    })
  }

  const budget = request.budget || est.total
  const summary = itemSummary(request)

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      {/* header */}
      <div className="flex items-center gap-3 px-4 pt-1 pb-3">
        <button
          onClick={() => setCustStep('home')}
          className="press flex h-9 w-9 items-center justify-center rounded-full bg-slate-100 text-ink"
        >
          <ChevronLeft size={19} />
        </button>
        <h1 className="text-[18px] font-black tracking-tight">Book a mover</h1>
      </div>

      <div className="min-h-0 flex-1 overflow-y-auto px-5">
        {/* route */}
        <div className="card-soft p-1.5">
          <button
            onClick={() => setPicker('from')}
            className="press flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-left hover:bg-brand-50/60"
          >
            <span className="h-3.5 w-3.5 shrink-0 rounded-[4px] border-[3px] border-brand-600 bg-white" />
            <span className="min-w-0 flex-1">
              <span className="block text-[10px] font-bold tracking-[0.12em] text-muted uppercase">
                Pickup
              </span>
              <span className="block truncate text-[14px] font-semibold">{request.pickup.address}</span>
            </span>
          </button>
          <div className="mx-4 h-2.5 border-l-2 border-dashed border-line" />
          <button
            onClick={() => setPicker('to')}
            className="press flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-left hover:bg-brand-50/60"
          >
            <span className="h-3.5 w-3.5 shrink-0 rounded-[4px] bg-ink" />
            <span className="min-w-0 flex-1">
              <span className="block text-[10px] font-bold tracking-[0.12em] text-muted uppercase">
                Drop-off
              </span>
              <span className="block truncate text-[14px] font-semibold">{request.dropoff.address}</span>
            </span>
          </button>
        </div>

        {/* items */}
        <SectionTitle icon={<Sparkles size={14} />} title="What are you moving?" />
        <div className="grid grid-cols-2 gap-2">
          {ITEMS.map((it) => {
            const qty = qtyOf(it.id)
            return (
              <div
                key={it.id}
                role="button"
                tabIndex={0}
                onClick={() => setItemQty(it.id, qty > 0 ? 0 : 1)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter' || e.key === ' ') setItemQty(it.id, qty > 0 ? 0 : 1)
                }}
                className={cn(
                  'press flex h-full cursor-pointer flex-col rounded-2xl border p-2.5 text-left',
                  qty > 0
                    ? 'border-brand-500 bg-brand-50/70 shadow-[0_6px_16px_-12px_rgba(11,95,214,0.9)]'
                    : 'border-line bg-white',
                )}
              >
                <div className="flex items-center gap-2.5">
                  <span
                    className={cn(
                      'flex h-9 w-9 shrink-0 items-center justify-center rounded-xl',
                      qty > 0 ? 'bg-brand-600 text-white' : 'bg-slate-100 text-muted',
                    )}
                  >
                    <ItemIcon icon={it.icon} size={18} />
                  </span>
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-[12.5px] font-bold leading-tight text-ink">
                      {it.label}
                    </span>
                    <span className="text-[10.5px] text-muted">{it.units} load units</span>
                  </span>
                </div>
                {qty > 0 && (
                  <span className="mt-2 flex justify-end" onClick={(e) => e.stopPropagation()}>
                    <Stepper value={qty} onChange={(v) => setItemQty(it.id, v)} min={0} />
                  </span>
                )}
              </div>
            )
          })}
        </div>

        {/* vehicle */}
        <SectionTitle icon={<Navigation size={14} />} title="Choose a vehicle" />
        <div className="scroll-x no-scrollbar -mx-5 px-5">
          {VEHICLES.map((v) => {
            const on = request.vehicleId === v.id
            return (
              <button
                key={v.id}
                onClick={() => updateRequest({ vehicleId: v.id })}
                className={cn(
                  'press relative w-[146px] shrink-0 rounded-2xl border p-3 text-left',
                  on
                    ? 'border-brand-600 bg-brand-600 text-white shadow-[0_12px_26px_-14px_rgba(11,95,214,1)]'
                    : 'border-line bg-white text-ink',
                )}
              >
                {on && (
                  <span className="absolute top-2.5 right-2.5 flex h-5 w-5 items-center justify-center rounded-full bg-white text-brand-600">
                    <Check size={13} strokeWidth={3} />
                  </span>
                )}
                <VehicleGlyph kind={v.icon} size={30} />
                <p className="mt-2 text-[13.5px] font-bold">{v.name}</p>
                <p className={cn('text-[11px]', on ? 'text-white/70' : 'text-muted')}>{v.detail}</p>
                <p className="mt-1.5 text-[14px] font-black">{fmtZAR(priceForVehicle(v.id))}</p>
                {v.eco && (
                  <span className="mt-1 inline-block rounded-full bg-mint/20 px-1.5 py-0.5 text-[9.5px] font-bold text-[#07836f]">
                    ZERO EMISSIONS
                  </span>
                )}
                {!v.eco && v.note && (
                  <span
                    className={cn(
                      'mt-1 inline-block rounded-full px-1.5 py-0.5 text-[9.5px] font-bold',
                      on ? 'bg-white/15 text-white/80' : 'bg-slate-100 text-muted',
                    )}
                  >
                    {v.note.toUpperCase()}
                  </span>
                )}
              </button>
            )
          })}
        </div>

        {/* extras */}
        <SectionTitle icon={<SlidersHorizontal size={14} />} title="Add extras" />
        <div className="grid grid-cols-2 gap-2">
          {EXTRAS.map((x) => {
            const on = request.extras.includes(x.id)
            return (
              <button
                key={x.id}
                onClick={() => toggleExtra(x.id)}
                className={cn(
                  'press flex items-center gap-2.5 rounded-2xl border p-2.5 text-left',
                  on ? 'border-brand-500 bg-brand-50/70' : 'border-line bg-white',
                )}
              >
                <span
                  className={cn(
                    'flex h-9 w-9 shrink-0 items-center justify-center rounded-xl',
                    on ? 'bg-brand-600 text-white' : 'bg-slate-100 text-muted',
                  )}
                >
                  <ItemIcon icon={x.icon} size={18} />
                </span>
                <span className="min-w-0 flex-1">
                  <span className="block truncate text-[12.5px] font-bold leading-tight">{x.label}</span>
                  <span className="text-[11px] text-muted">+{fmtZAR(x.price)}</span>
                </span>
              </button>
            )
          })}
        </div>

        {/* when */}
        <SectionTitle icon={<Check size={14} />} title="When do you need it?" />
        <Segmented
          value={request.when}
          onChange={(when) => updateRequest({ when })}
          options={[
            { value: 'now', label: 'Now' },
            { value: 'hour', label: 'In 1 hour' },
            { value: 'schedule', label: 'Schedule' },
          ]}
        />

        {/* payment */}
        <SectionTitle icon={<Check size={14} />} title="Payment method" />
        <Segmented
          value={request.payment}
          onChange={(payment) => updateRequest({ payment })}
          options={[
            { value: 'cash', label: 'Cash' },
            { value: 'card', label: 'Card' },
            { value: 'eft', label: 'EFT' },
          ]}
        />

        {/* notes + photos */}
        <SectionTitle icon={<PenLine size={14} />} title="Notes for the driver" />
        <textarea
          value={request.notes}
          onChange={(e) => updateRequest({ notes: e.target.value })}
          placeholder="e.g. 2nd floor, no lift. Sofa is a 3-seater, legs removable."
          rows={3}
          className="input-field resize-none"
        />
        <button
          onClick={() => {
            updateRequest({ photos: Math.min(4, request.photos + 1) })
            showToast('Photo added to the job')
          }}
          className="press mt-2 flex w-full items-center justify-center gap-2 rounded-xl border border-dashed border-brand-200 bg-brand-50/50 py-3 text-[13px] font-bold text-brand-700"
        >
          <Camera size={16} />
          {request.photos > 0
            ? `${request.photos} photo${request.photos > 1 ? 's' : ''} attached · tap to add more`
            : 'Add photos of the items'}
        </button>

        {/* budget */}
        <SectionTitle icon={<TrendingUp size={14} />} title="Your budget" />
        <div className="card-soft p-4">
          <div className="flex items-end justify-between">
            <div>
              <p className="text-[11px] font-bold tracking-[0.1em] text-muted uppercase">
                Max you'll pay
              </p>
              <p className="tnum text-[30px] leading-none font-black text-brand-700">{fmtZAR(budget)}</p>
            </div>
            <div className="text-right">
              <p className="text-[11px] font-bold tracking-[0.1em] text-muted uppercase">
                Market range
              </p>
              <p className="tnum text-[13.5px] font-bold text-ink">
                {fmtZAR(est.min)} – {fmtZAR(est.max)}
              </p>
            </div>
          </div>
          <input
            type="range"
            min={est.min}
            max={est.max}
            step={10}
            value={Math.min(Math.max(budget, est.min), est.max)}
            onChange={(e) => {
              setBudgetTouched(true)
              updateRequest({ budget: Number(e.target.value) })
            }}
            className="mt-3 w-full accent-brand-600"
          />
          <div className="mt-1 flex items-center gap-2 text-[11.5px] font-semibold">
            <Badge tone={est.demand === 'high' ? 'amber' : 'mint'}>
              {est.demand === 'high' ? 'High demand' : est.demand === 'normal' ? 'Normal' : 'Low'}
            </Badge>
            <span className="text-muted">{est.demandNote}</span>
          </div>
        </div>

        {/* summary */}
        <div className="card-soft mt-3 divide-y divide-line">
          <SummaryRow label="Trip" value={`${est.distanceKm.toFixed(1)} km · ${est.units} load units`} />
          <SummaryRow label="Items" value={summary.length ? summary.join(', ') : 'Nothing selected'} />
          <SummaryRow
            label="Extras"
            value={
              request.extras.length
                ? request.extras.map((e) => EXTRAS.find((x) => x.id === e)?.label).join(', ')
                : 'None'
            }
          />
          <SummaryRow label="Budget" value={fmtZAR(budget)} strong />
        </div>

        <div className="h-4" />
      </div>

      {/* sticky footer */}
      <div className="safe-b shrink-0 border-t border-line bg-white px-5 pt-3 pb-3">
        <Button
          full
          size="lg"
          onClick={() => {
            void submitRequest()
          }}
          icon={<ArrowRightLeft size={16} className="rotate-180" />}
        >
          Get quotes · est. {fmtZAR(est.total)}
        </Button>
        <p className="mt-1.5 text-center text-[11px] text-muted">
          Free to request · drivers set their own price · you choose
        </p>
      </div>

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

function SectionTitle({ icon, title }: { icon: React.ReactNode; title: string }) {
  return (
    <div className="mt-5 mb-2 flex items-center gap-2">
      <span className="flex h-6 w-6 items-center justify-center rounded-lg bg-brand-50 text-brand-600">
        {icon}
      </span>
      <h2 className="text-[14.5px] font-bold tracking-tight">{title}</h2>
    </div>
  )
}

function SummaryRow({ label, value, strong }: { label: string; value: string; strong?: boolean }) {
  return (
    <div className="flex items-center justify-between gap-3 py-2.5">
      <span className="text-[12.5px] text-muted">{label}</span>
      <span
        className={cn(
          'max-w-[62%] truncate text-right text-[13px]',
          strong ? 'font-black text-brand-700' : 'font-semibold text-ink-2',
        )}
      >
        {value}
      </span>
    </div>
  )
}
