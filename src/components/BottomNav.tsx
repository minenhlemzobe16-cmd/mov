import type { ReactNode } from 'react'
import { cn } from './UI'

export interface NavItem {
  id: string
  label: string
  icon: ReactNode
  badge?: number
}

export function BottomNav({
  items,
  active,
  onChange,
}: {
  items: NavItem[]
  active: string
  onChange: (id: string) => void
}) {
  return (
    <div className="safe-b shrink-0 border-t border-line bg-white/95 px-2 pt-1.5 pb-1.5 backdrop-blur">
      <div className="flex items-stretch justify-around">
        {items.map((it) => {
          const on = it.id === active
          return (
            <button
              key={it.id}
              onClick={() => onChange(it.id)}
              className="press relative flex flex-1 flex-col items-center gap-0.5 py-1.5"
            >
              <span className="relative">
                <span
                  className={cn(
                    'flex h-8 w-14 items-center justify-center rounded-full transition-colors',
                    on ? 'bg-brand-50 text-brand-600' : 'text-slate-400',
                  )}
                >
                  {it.icon}
                </span>
                {it.badge ? (
                  <span className="absolute -top-0.5 right-1.5 flex h-4 min-w-4 items-center justify-center rounded-full bg-coral px-1 text-[10px] font-bold text-white">
                    {it.badge}
                  </span>
                ) : null}
              </span>
              <span
                className={cn(
                  'text-[10.5px] font-bold tracking-tight',
                  on ? 'text-brand-700' : 'text-slate-400',
                )}
              >
                {it.label}
              </span>
            </button>
          )
        })}
      </div>
    </div>
  )
}
