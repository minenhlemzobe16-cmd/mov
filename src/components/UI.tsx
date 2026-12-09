import type { ReactNode } from 'react'
import {
  BadgeCheck,
  Box,
  Bike,
  BedDouble,
  Hammer,
  Layers,
  Leaf,
  Package,
  Piano,
  Refrigerator,
  Shield,
  Sofa,
  Star,
  Table,
  TreePine,
  Tv,
  Users,
  WashingMachine,
  X,
} from 'lucide-react'

export function cn(...parts: (string | false | null | undefined)[]) {
  return parts.filter(Boolean).join(' ')
}

/* ------------------------------------------------------------------ Button */

type ButtonVariant = 'primary' | 'dark' | 'soft' | 'outline' | 'danger' | 'ghost'

export function Button({
  children,
  variant = 'primary',
  size = 'md',
  full,
  className,
  icon,
  disabled,
  onClick,
  type = 'button',
}: {
  children?: ReactNode
  variant?: ButtonVariant
  size?: 'sm' | 'md' | 'lg'
  full?: boolean
  className?: string
  icon?: ReactNode
  disabled?: boolean
  onClick?: () => void
  type?: 'button' | 'submit'
}) {
  const base =
    'press inline-flex items-center justify-center gap-2 rounded-full font-semibold tracking-tight disabled:opacity-40 disabled:pointer-events-none'
  const sizes = {
    sm: 'h-9 px-4 text-[13px]',
    md: 'h-12 px-5 text-[15px]',
    lg: 'h-14 px-6 text-[16px]',
  }[size]
  const variants: Record<ButtonVariant, string> = {
    primary: 'btn-primary',
    dark: 'btn-dark',
    soft: 'bg-brand-50 text-brand-700 border border-brand-100',
    outline: 'bg-white text-ink border border-line',
    danger: 'bg-coral/10 text-coral border border-coral/20',
    ghost: 'bg-transparent text-muted',
  }
  return (
    <button
      type={type}
      disabled={disabled}
      onClick={onClick}
      className={cn(base, sizes, variants[variant], full && 'w-full', className)}
    >
      {icon}
      {children}
    </button>
  )
}

export function IconBtn({
  children,
  className,
  onClick,
  label,
}: {
  children: ReactNode
  className?: string
  onClick?: () => void
  label?: string
}) {
  return (
    <button
      aria-label={label}
      onClick={onClick}
      className={cn(
        'press inline-flex h-10 w-10 items-center justify-center rounded-full bg-white text-ink shadow-[0_2px_10px_rgba(8,31,65,0.10)]',
        className,
      )}
    >
      {children}
    </button>
  )
}

/* -------------------------------------------------------------------- Chip */

export function Chip({
  children,
  active,
  onClick,
  className,
  icon,
}: {
  children: ReactNode
  active?: boolean
  onClick?: () => void
  className?: string
  icon?: ReactNode
}) {
  return (
    <button
      onClick={onClick}
      className={cn(
        'press inline-flex shrink-0 items-center gap-1.5 rounded-full border px-3.5 py-2 text-[13px] font-semibold whitespace-nowrap',
        active
          ? 'border-brand-600 bg-brand-600 text-white shadow-[0_6px_16px_-8px_rgba(11,95,214,0.9)]'
          : 'border-line bg-white text-ink-2',
        className,
      )}
    >
      {icon}
      {children}
    </button>
  )
}

/* ------------------------------------------------------------------- Stars */

export function Stars({
  value,
  onChange,
  size = 16,
  className,
}: {
  value: number
  onChange?: (v: number) => void
  size?: number
  className?: string
}) {
  return (
    <span className={cn('inline-flex items-center gap-0.5', className)}>
      {[1, 2, 3, 4, 5].map((i) => {
        const filled = value >= i - 0.25
        const half = !filled && value >= i - 0.75
        return (
          <button
            key={i}
            type="button"
            disabled={!onChange}
            onClick={() => onChange?.(i)}
            className={cn(onChange && 'press transition-transform hover:scale-110')}
          >
            <Star
              size={size}
              className={cn(
                filled || half ? 'fill-amber text-amber' : 'fill-transparent text-line',
                half && 'opacity-60',
              )}
            />
          </button>
        )
      })}
    </span>
  )
}

/* ------------------------------------------------------------------ Avatar */

const AVATAR_GRADIENTS = [
  'from-brand-500 to-brand-800',
  'from-[#3aa9ff] to-[#0a4ca8]',
  'from-[#5b8def] to-[#123a80]',
  'from-[#2ee6c5] to-[#0b5fd6]',
  'from-[#8b5cf6] to-[#1d4ed8]',
]

export function Avatar({
  name,
  size = 44,
  className,
  online,
}: {
  name: string
  size?: number
  className?: string
  online?: boolean
}) {
  const h = name.split('').reduce((a, c) => a + c.charCodeAt(0), 0)
  const g = AVATAR_GRADIENTS[h % AVATAR_GRADIENTS.length]
  const initials = name
    .split(' ')
    .map((w) => w[0])
    .slice(0, 2)
    .join('')
    .toUpperCase()
  return (
    <span
      className={cn(
        'relative inline-flex shrink-0 items-center justify-center rounded-full bg-gradient-to-br font-bold text-white',
        g,
        className,
      )}
      style={{ width: size, height: size, fontSize: size * 0.36 }}
    >
      {initials}
      {online && (
        <span className="absolute -right-0.5 -bottom-0.5 h-3.5 w-3.5 rounded-full border-[3px] border-white bg-mint" />
      )}
    </span>
  )
}

/* ------------------------------------------------------------------ Badge */

export function Badge({
  children,
  tone = 'brand',
  className,
}: {
  children: ReactNode
  tone?: 'brand' | 'mint' | 'amber' | 'neutral' | 'ink'
  className?: string
}) {
  const tones = {
    brand: 'bg-brand-50 text-brand-700 border-brand-100',
    mint: 'bg-mint/10 text-[#07836f] border-mint/25',
    amber: 'bg-amber/15 text-[#9a6200] border-amber/25',
    neutral: 'bg-slate-100 text-muted border-slate-200',
    ink: 'bg-ink text-white border-ink',
  }[tone]
  return (
    <span
      className={cn(
        'inline-flex items-center gap-1 rounded-full border px-2 py-0.5 text-[11px] font-bold tracking-tight',
        tones,
        className,
      )}
    >
      {children}
    </span>
  )
}

/* ----------------------------------------------------------------- Stepper */

export function Stepper({
  value,
  onChange,
  min = 0,
  max = 9,
}: {
  value: number
  onChange: (v: number) => void
  min?: number
  max?: number
}) {
  return (
    <span className="inline-flex items-center gap-1 rounded-full bg-brand-50 p-1">
      <button
        onClick={() => onChange(Math.max(min, value - 1))}
        className="press flex h-7 w-7 items-center justify-center rounded-full bg-white text-brand-700 shadow-sm"
      >
        −
      </button>
      <span className="tnum w-5 text-center text-sm font-bold text-brand-800">{value}</span>
      <button
        onClick={() => onChange(Math.min(max, value + 1))}
        className="press flex h-7 w-7 items-center justify-center rounded-full bg-brand-600 text-white shadow-sm"
      >
        +
      </button>
    </span>
  )
}

/* ------------------------------------------------------------------- Sheet */

export function Sheet({
  open,
  onClose,
  title,
  children,
}: {
  open: boolean
  onClose: () => void
  title?: string
  children: ReactNode
}) {
  if (!open) return null
  return (
    <div className="absolute inset-0 z-50 flex flex-col justify-end">
      <button
        aria-label="Dismiss"
        onClick={onClose}
        className="absolute inset-0 bg-ink/45 backdrop-blur-[2px]"
      />
      <div className="animate-slide-up relative max-h-[82%] overflow-y-auto rounded-t-[28px] bg-white sheet-shadow">
        <div className="sticky top-0 z-10 bg-white pt-2.5 pb-1">
          <div className="mx-auto h-1 w-10 rounded-full bg-line" />
        </div>
        {title && (
          <div className="sticky top-6 z-10 flex items-center justify-between bg-white px-5 pb-2">
            <h3 className="text-[17px] font-bold tracking-tight">{title}</h3>
            <IconBtn onClick={onClose} className="h-8 w-8 bg-slate-100 shadow-none" label="Close">
              <X size={16} />
            </IconBtn>
          </div>
        )}
        <div className="px-5 pt-1 pb-8">{children}</div>
      </div>
    </div>
  )
}

/* ------------------------------------------------------------------- Toast */

export function Toast({ message }: { message: string | null }) {
  if (!message) return null
  return (
    <div className="animate-toast-in absolute bottom-24 left-1/2 z-[60] w-[86%] max-w-sm">
      <div className="rounded-2xl bg-ink px-4 py-3 text-center text-[13px] font-semibold text-white shadow-2xl">
        {message}
      </div>
    </div>
  )
}

/* --------------------------------------------------------------- Segmented */

export function Segmented<T extends string>({
  options,
  value,
  onChange,
}: {
  options: { value: T; label: string }[]
  value: T
  onChange: (v: T) => void
}) {
  return (
    <div className="flex rounded-xl bg-slate-100 p-1">
      {options.map((o) => (
        <button
          key={o.value}
          onClick={() => onChange(o.value)}
          className={cn(
            'flex-1 rounded-lg px-2 py-2 text-[13px] font-bold transition-all',
            value === o.value ? 'bg-white text-ink shadow-sm' : 'text-muted',
          )}
        >
          {o.label}
        </button>
      ))}
    </div>
  )
}

/* -------------------------------------------------------------------- Rows */

export function Row({
  label,
  value,
  strong,
  hint,
}: {
  label: ReactNode
  value: ReactNode
  strong?: boolean
  hint?: string
}) {
  return (
    <div className="flex items-center justify-between px-3.5 py-2">
      <span className="text-[13.5px] text-muted">
        {label}
        {hint && <span className="block text-[11.5px] text-slate-400">{hint}</span>}
      </span>
      <span className={cn('text-[14px]', strong ? 'font-bold text-ink' : 'font-semibold text-ink-2')}>
        {value}
      </span>
    </div>
  )
}

/* ------------------------------------------------------------------- Icons */

const ITEM_ICONS: Record<string, ReactNode> = {
  sofa: <Sofa size={20} />,
  fridge: <Refrigerator size={20} />,
  washer: <WashingMachine size={20} />,
  bed: <BedDouble size={20} />,
  table: <Table size={20} />,
  tv: <Tv size={20} />,
  boxes: <Package size={20} />,
  rubble: <Hammer size={20} />,
  garden: <TreePine size={20} />,
  bike: <Bike size={20} />,
  piano: <Piano size={20} />,
  safe: <Shield size={20} />,
  strap: <Box size={20} />,
  blanket: <Layers size={20} />,
  helper: <Users size={20} />,
  stairs: <Sofa size={20} />,
  pallet: <Box size={20} />,
  hoist: <Hammer size={20} />,
}

export function ItemIcon({ icon, size = 20 }: { icon: string; size?: number }) {
  const el = ITEM_ICONS[icon]
  if (!el) return <Box size={size} />
  return <span style={{ display: 'inline-flex' }}>{el}</span>
}

export function VehicleGlyph({
  kind,
  size = 34,
  className,
}: {
  kind: 'bakkie' | 'van' | 'truck' | 'bigtruck' | 'ev'
  size?: number
  className?: string
}) {
  const common = {
    width: size * 1.5,
    height: size,
    viewBox: '0 0 48 32',
    fill: 'none',
    xmlns: 'http://www.w3.org/2000/svg',
    className,
  } as const

  const body = (() => {
    switch (kind) {
      case 'bakkie':
        return (
          <>
            <path
              d="M3 22V12c0-1.1.9-2 2-2h14l4 5h9c1.7 0 3.2.8 4 2.2l3.4 5.6c.4.6.6 1.3.6 2v3h-4a4 4 0 0 0-8 0H17a4 4 0 0 0-8 0H3v-2z"
              fill="currentColor"
              opacity="0.18"
            />
            <path
              d="M3 22V12c0-1.1.9-2 2-2h14l4 5h9c1.7 0 3.2.8 4 2.2l3.4 5.6c.4.6.6 1.3.6 2v3h-4a4 4 0 0 0-8 0H17a4 4 0 0 0-8 0H3v-2z"
              stroke="currentColor"
              strokeWidth="1.6"
              strokeLinejoin="round"
            />
            <circle cx="13" cy="26" r="3.2" stroke="currentColor" strokeWidth="1.6" />
            <circle cx="33" cy="26" r="3.2" stroke="currentColor" strokeWidth="1.6" />
          </>
        )
      case 'van':
        return (
          <>
            <path
              d="M4 24V9c0-.6.4-1 1-1h21c.5 0 1 .2 1.3.6L36 19v5h-3a4 4 0 0 0-8 0H15a4 4 0 0 0-8 0H4v-1z"
              fill="currentColor"
              opacity="0.18"
            />
            <path
              d="M4 24V9c0-.6.4-1 1-1h21c.5 0 1 .2 1.3.6L36 19v5h-3a4 4 0 0 0-8 0H15a4 4 0 0 0-8 0H4v-1z"
              stroke="currentColor"
              strokeWidth="1.6"
              strokeLinejoin="round"
            />
            <circle cx="11" cy="26" r="3.2" stroke="currentColor" strokeWidth="1.6" />
            <circle cx="29" cy="26" r="3.2" stroke="currentColor" strokeWidth="1.6" />
          </>
        )
      case 'truck':
        return (
          <>
            <rect x="3" y="8" width="25" height="16" rx="2" fill="currentColor" opacity="0.18" />
            <rect x="3" y="8" width="25" height="16" rx="2" stroke="currentColor" strokeWidth="1.6" />
            <path
              d="M28 13h8l6 5.5V24h-14v-11z"
              stroke="currentColor"
              strokeWidth="1.6"
              strokeLinejoin="round"
            />
            <circle cx="12" cy="26" r="3.2" stroke="currentColor" strokeWidth="1.6" />
            <circle cx="33" cy="26" r="3.2" stroke="currentColor" strokeWidth="1.6" />
          </>
        )
      case 'bigtruck':
        return (
          <>
            <rect x="2" y="6" width="27" height="18" rx="2" fill="currentColor" opacity="0.18" />
            <rect x="2" y="6" width="27" height="18" rx="2" stroke="currentColor" strokeWidth="1.6" />
            <path d="M29 11h9l7 6v7H29V11z" stroke="currentColor" strokeWidth="1.6" strokeLinejoin="round" />
            <path d="M6 10v10M14 10v10M22 10v10" stroke="currentColor" strokeWidth="1.1" opacity="0.6" />
            <circle cx="11" cy="26" r="3.2" stroke="currentColor" strokeWidth="1.6" />
            <circle cx="34" cy="26" r="3.2" stroke="currentColor" strokeWidth="1.6" />
          </>
        )
      case 'ev':
        return (
          <>
            <path
              d="M4 24V9c0-.6.4-1 1-1h21c.5 0 1 .2 1.3.6L36 19v5h-3a4 4 0 0 0-8 0H15a4 4 0 0 0-8 0H4v-1z"
              fill="currentColor"
              opacity="0.18"
            />
            <path
              d="M4 24V9c0-.6.4-1 1-1h21c.5 0 1 .2 1.3.6L36 19v5h-3a4 4 0 0 0-8 0H15a4 4 0 0 0-8 0H4v-1z"
              stroke="currentColor"
              strokeWidth="1.6"
              strokeLinejoin="round"
            />
            <path
              d="M22 12.5l-4 4h3l-1 4 4-4.5h-3l1-3.5z"
              fill="currentColor"
            />
            <circle cx="11" cy="26" r="3.2" stroke="currentColor" strokeWidth="1.6" />
            <circle cx="29" cy="26" r="3.2" stroke="currentColor" strokeWidth="1.6" />
          </>
        )
    }
  })()

  return <svg {...common}>{body}</svg>
}

export function VerifiedBadge({ label = 'Verified' }: { label?: string }) {
  return (
    <span className="inline-flex items-center gap-1 text-[11.5px] font-bold text-brand-600">
      <BadgeCheck size={14} strokeWidth={2.6} />
      {label}
    </span>
  )
}

export function EcoBadge() {
  return (
    <span className="inline-flex items-center gap-1 text-[11.5px] font-bold text-[#07836f]">
      <Leaf size={14} strokeWidth={2.6} />
      Eco
    </span>
  )
}
