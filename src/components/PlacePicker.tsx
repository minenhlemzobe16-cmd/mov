import { useState } from 'react'
import { MapPin, Search } from 'lucide-react'
import { PLACES } from '../lib/data'
import type { Place } from '../lib/types'
import { Sheet } from './UI'

export function PlacePicker({
  open,
  onClose,
  onPick,
  title = 'Choose a location',
}: {
  open: boolean
  onClose: () => void
  onPick: (p: Place) => void
  title?: string
}) {
  const [q, setQ] = useState('')
  const list = PLACES.filter(
    (p) =>
      p.label.toLowerCase().includes(q.toLowerCase()) ||
      p.address.toLowerCase().includes(q.toLowerCase()),
  )

  return (
    <Sheet open={open} onClose={onClose} title={title}>
      <div className="relative mb-3">
        <Search
          size={16}
          className="absolute top-1/2 left-3 -translate-y-1/2 text-slate-400"
        />
        <input
          value={q}
          onChange={(e) => setQ(e.target.value)}
          placeholder="Search suburb or street"
          className="input-field pl-9"
        />
      </div>
      <div className="space-y-1">
        {list.map((p) => (
          <button
            key={p.id}
            onClick={() => {
              onPick(p)
              onClose()
            }}
            className="press flex w-full items-center gap-3 rounded-xl px-2 py-2.5 text-left hover:bg-brand-50"
          >
            <span className="flex h-9 w-9 items-center justify-center rounded-full bg-brand-50 text-brand-600">
              <MapPin size={16} />
            </span>
            <span>
              <span className="block text-[14px] font-bold text-ink">{p.label}</span>
              <span className="block text-[12.5px] text-muted">{p.address}</span>
            </span>
          </button>
        ))}
        {list.length === 0 && (
          <p className="py-8 text-center text-[13px] text-muted">No places found</p>
        )}
      </div>
    </Sheet>
  )
}
