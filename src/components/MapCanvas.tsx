import { useEffect, useMemo, useRef, useState } from 'react'
import type { Place } from '../lib/types'
import { cn } from './UI'

export interface Point {
  x: number
  y: number
}

function mulberry32(seed: number) {
  let a = seed
  return () => {
    a |= 0
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function hash(str: string) {
  let h = 2166136261
  for (let i = 0; i < str.length; i++) {
    h ^= str.charCodeAt(i)
    h = Math.imul(h, 16777619)
  }
  return h >>> 0
}

function buildRoute(a: Place, b: Place): Point[] {
  const rnd = mulberry32(hash(a.id + b.id))
  const dx = b.x - a.x
  const dy = b.y - a.y
  const j = (n: number) => (rnd() - 0.5) * n
  const pts: Point[] = [
    { x: a.x, y: a.y },
    { x: a.x + dx * 0.12 + j(2), y: a.y + dy * 0.06 },
    { x: a.x + dx * 0.12 + j(2), y: a.y + dy * 0.62 + j(3) },
    { x: a.x + dx * 0.55 + j(3), y: a.y + dy * 0.62 + j(3) },
    { x: a.x + dx * 0.55 + j(3), y: b.y },
    { x: b.x, y: b.y },
  ]
  return pts
}

function smoothPath(pts: Point[]) {
  if (pts.length < 2) return ''
  let d = `M ${pts[0].x.toFixed(2)} ${pts[0].y.toFixed(2)}`
  for (let i = 1; i < pts.length - 1; i++) {
    const mid = {
      x: (pts[i].x + pts[i + 1].x) / 2,
      y: (pts[i].y + pts[i + 1].y) / 2,
    }
    d += ` Q ${pts[i].x.toFixed(2)} ${pts[i].y.toFixed(2)} ${mid.x.toFixed(2)} ${mid.y.toFixed(2)}`
  }
  const last = pts[pts.length - 1]
  d += ` L ${last.x.toFixed(2)} ${last.y.toFixed(2)}`
  return d
}

const DISTRICTS = [
  { label: 'Umhlanga', x: 76, y: 9 },
  { label: 'Westville', x: 38, y: 19 },
  { label: 'Berea', x: 47, y: 35 },
  { label: 'Durban CBD', x: 59, y: 44 },
  { label: 'Glenwood', x: 53, y: 54 },
  { label: 'Umgeni', x: 68, y: 21 },
  { label: 'Pinetown', x: 44, y: 64 },
  { label: 'Chatsworth', x: 64, y: 79 },
  { label: 'Phoenix', x: 36, y: 72 },
  { label: 'Amanzimtoti', x: 73, y: 92 },
]

export function MapCanvas({
  pickup,
  dropoff,
  driverProgress,
  showDriver = false,
  showRoute = true,
  className = '',
  dimmed = false,
}: {
  pickup?: Place
  dropoff?: Place
  driverProgress?: number
  showDriver?: boolean
  showRoute?: boolean
  className?: string
  dimmed?: boolean
}) {
  const pathRef = useRef<SVGPathElement | null>(null)
  const wrapRef = useRef<HTMLDivElement | null>(null)
  const [size, setSize] = useState({ w: 392, h: 200 })
  const [driver, setDriver] = useState<{ x: number; y: number; angle: number } | null>(null)

  useEffect(() => {
    const el = wrapRef.current
    if (!el) return
    const measure = () =>
      setSize({ w: el.clientWidth || 392, h: el.clientHeight || 200 })
    measure()
    const ro = new ResizeObserver(measure)
    ro.observe(el)
    return () => ro.disconnect()
  }, [])

  const route = useMemo(() => {
    if (!pickup || !dropoff) return null
    const pts = buildRoute(pickup, dropoff)
    return { pts, d: smoothPath(pts) }
  }, [pickup, dropoff])

  const view = useMemo(() => {
    const pts: Point[] = []
    if (pickup) pts.push({ x: pickup.x, y: pickup.y })
    if (dropoff) pts.push({ x: dropoff.x, y: dropoff.y })
    const aspect = Math.max(0.6, size.w / Math.max(1, size.h))
    if (pts.length === 0) {
      const h = 100
      const w = h * aspect
      return { x: 50 - w / 2, y: 0, w, h }
    }
    const minX = Math.min(...pts.map((p) => p.x))
    const maxX = Math.max(...pts.map((p) => p.x))
    const minY = Math.min(...pts.map((p) => p.y))
    const maxY = Math.max(...pts.map((p) => p.y))
    const cx = (minX + maxX) / 2
    const cy = (minY + maxY) / 2
    const spanX = Math.max(maxX - minX, 12)
    const spanY = Math.max(maxY - minY, 12)
    let w: number
    let h: number
    if (spanX / spanY > aspect) {
      w = spanX * 1.45
      h = w / aspect
    } else {
      h = spanY * 1.45
      w = h * aspect
    }
    return { x: cx - w / 2, y: cy - h / 2, w, h }
  }, [pickup, dropoff, size])

  const buildings = useMemo(() => {
    const rnd = mulberry32(1337)
    const out: { x: number; y: number; w: number; h: number; fill: string }[] = []
    for (let i = 0; i < 420; i++) {
      const x = rnd() * 100
      const y = rnd() * 100
      if (x < 18 - y * 0.35) continue
      if (x > 72 && x < 88 && y > 56 && y < 78) continue
      const r = rnd()
      const fill = r > 0.94 ? '#e7f2e0' : r > 0.88 ? '#f4efe4' : r > 0.7 ? '#eef4fd' : '#f7fafe'
      out.push({ x, y, w: 0.7 + rnd() * 2.1, h: 0.6 + rnd() * 1.6, fill })
    }
    return out
  }, [])

  useEffect(() => {
    if (!showDriver || !pathRef.current || driverProgress === undefined) {
      setDriver(null)
      return
    }
    const path = pathRef.current
    const len = path.getTotalLength()
    const p = path.getPointAtLength(Math.max(0, Math.min(1, driverProgress)) * len)
    const p2 = path.getPointAtLength(
      Math.max(0, Math.min(1, driverProgress)) * len + 0.9,
    )
    const angle = (Math.atan2(p2.y - p.y, p2.x - p.x) * 180) / Math.PI
    setDriver({ x: p.x, y: p.y, angle })
  }, [driverProgress, showDriver, route])

  const roadLines = useMemo(() => {
    const minor: number[] = []
    const major: number[] = []
    for (let v = -20; v <= 120; v += 2.6) {
      if (Math.abs(v % 13) < 0.01) major.push(v)
      else minor.push(v)
    }
    return { minor, major }
  }, [])

  return (
    <div ref={wrapRef} className={cn('absolute inset-0', className)}>
      <svg
        viewBox={`${view.x} ${view.y} ${view.w} ${view.h}`}
        preserveAspectRatio="xMidYMid slice"
        className="h-full w-full"
      >
      <defs>
        <linearGradient id="waterGrad" x1="0" y1="0" x2="1" y2="1">
          <stop offset="0%" stopColor="#bcdcf6" />
          <stop offset="100%" stopColor="#d3e8fb" />
        </linearGradient>
        <filter id="markerShadow" x="-50%" y="-50%" width="200%" height="200%">
          <feDropShadow dx="0" dy="1.5" stdDeviation="1.6" floodOpacity="0.35" />
        </filter>
      </defs>

      {/* land */}
      <rect x="-60" y="-60" width="220" height="220" fill="#e9eff8" />

      {/* ocean */}
      <path
        d="M -40 62 C -6 74, 2 84, 8 100 L -40 120 Z"
        fill="url(#waterGrad)"
      />
      <path d="M -40 62 C -6 74, 2 84, 8 100" stroke="#a9d0ef" strokeWidth="0.5" fill="none" />

      {/* park */}
      <rect x="73" y="57" width="14" height="20" rx="4" fill="#d7ecd1" />
      <rect x="73" y="57" width="14" height="20" rx="4" fill="none" stroke="#c3e0bb" strokeWidth="0.4" />

      {/* city blocks */}
      {buildings.map((b, i) => (
        <rect
          key={i}
          x={b.x}
          y={b.y}
          width={b.w}
          height={b.h}
          rx="0.25"
          fill={b.fill}
          stroke="#e3ebf6"
          strokeWidth="0.12"
        />
      ))}

      {/* river */}
      <path
        d="M 67 -10 C 63 12, 70 26, 64 42 C 58 58, 64 74, 59 92 C 57 99, 58 104, 58 110"
        stroke="#e3edf8"
        strokeWidth="2.2"
        fill="none"
        strokeLinecap="round"
      />
      <path
        d="M 67 -10 C 63 12, 70 26, 64 42 C 58 58, 64 74, 59 92 C 57 99, 58 104, 58 110"
        stroke="#c3ddf5"
        strokeWidth="1.2"
        fill="none"
        strokeLinecap="round"
      />

      {/* roads */}
      <g stroke="#dde5f1" strokeWidth="0.95" strokeLinecap="round">
        {roadLines.minor.map((v) => (
          <line key={`mx${v}`} x1={v} y1="-40" x2={v} y2="140" />
        ))}
        {roadLines.minor.map((v) => (
          <line key={`my${v}`} x1="-40" y1={v} x2="140" y2={v} />
        ))}
      </g>
      <g stroke="#ffffff" strokeWidth="0.62" strokeLinecap="round">
        {roadLines.minor.map((v) => (
          <line key={`wx${v}`} x1={v} y1="-40" x2={v} y2="140" />
        ))}
        {roadLines.minor.map((v) => (
          <line key={`wy${v}`} x1="-40" y1={v} x2="140" y2={v} />
        ))}
      </g>
      <g stroke="#cdd9ea" strokeWidth="1.9" strokeLinecap="round">
        {roadLines.major.map((v) => (
          <line key={`ax${v}`} x1={v} y1="-40" x2={v} y2="140" />
        ))}
        {roadLines.major.map((v) => (
          <line key={`ay${v}`} x1="-40" y1={v} x2="140" y2={v} />
        ))}
      </g>
      <g stroke="#ffffff" strokeWidth="1.25" strokeLinecap="round">
        {roadLines.major.map((v) => (
          <line key={`bx${v}`} x1={v} y1="-40" x2={v} y2="140" />
        ))}
        {roadLines.major.map((v) => (
          <line key={`by${v}`} x1="-40" y1={v} x2="140" y2={v} />
        ))}
      </g>

      {/* coastal highway */}
      <path
        d="M 4 104 C 16 92, 24 82, 30 70 C 36 58, 44 50, 58 44"
        stroke="#ffffff"
        strokeWidth="1.4"
        fill="none"
        strokeLinecap="round"
      />
      <path
        d="M 4 104 C 16 92, 24 82, 30 70 C 36 58, 44 50, 58 44"
        stroke="#e7c98a"
        strokeWidth="0.5"
        fill="none"
        strokeLinecap="round"
        opacity="0.8"
      />

      {/* suburb labels */}
      {DISTRICTS.map((d) => (
        <text
          key={d.label}
          x={d.x}
          y={d.y}
          textAnchor="middle"
          fontSize={Math.max(0.55, view.w * 0.028)}
          fill="#a6b5c9"
          fontWeight="700"
          letterSpacing="0.06"
        >
          {d.label.toUpperCase()}
        </text>
      ))}

      {/* route */}
      {route && showRoute && (
        <>
          <path
            d={route.d}
            fill="none"
            stroke="#ffffff"
            strokeWidth="2.6"
            strokeLinecap="round"
            strokeLinejoin="round"
            opacity={dimmed ? 0.5 : 0.95}
          />
          <path
            ref={pathRef}
            d={route.d}
            fill="none"
            stroke="#0b5fd6"
            strokeWidth="1.25"
            strokeLinecap="round"
            strokeLinejoin="round"
            opacity={dimmed ? 0.45 : 1}
          />
        </>
      )}

      {/* pickup marker */}
      {pickup && (
        <g filter="url(#markerShadow)">
          <rect
            x={pickup.x - 1.25}
            y={pickup.y - 1.25}
            width="2.5"
            height="2.5"
            rx="0.45"
            fill="#ffffff"
            stroke="#0b5fd6"
            strokeWidth="0.55"
          />
          <circle cx={pickup.x} cy={pickup.y} r="0.45" fill="#0b5fd6" />
        </g>
      )}

      {/* dropoff marker */}
      {dropoff && (
        <g filter="url(#markerShadow)">
          <rect
            x={dropoff.x - 1.35}
            y={dropoff.y - 1.35}
            width="2.7"
            height="2.7"
            rx="0.5"
            fill="#0b1524"
          />
          <rect
            x={dropoff.x - 0.55}
            y={dropoff.y - 0.55}
            width="1.1"
            height="1.1"
            rx="0.15"
            fill="#ffffff"
          />
        </g>
      )}

      {/* driver marker */}
      {showDriver && driver && (
        <g>
          <circle cx={driver.x} cy={driver.y} r="3" fill="#0b5fd6" opacity="0.22" className="animate-pulse-ring" />
          <g filter="url(#markerShadow)">
            <circle cx={driver.x} cy={driver.y} r="2.1" fill="#0b5fd6" stroke="#ffffff" strokeWidth="0.6" />
            <g
              transform={`translate(${driver.x} ${driver.y}) rotate(${driver.angle}) translate(-1.5 -1.5)`}
            >
              <svg width="3" height="3" viewBox="0 0 24 24">
                <path
                  d="M2 16V8c0-.6.4-1 1-1h9c.5 0 1 .2 1.3.6L16 11v5h-2a2.5 2.5 0 0 0-5 0H4a2 2 0 0 0-2-2zm17-4h-3V9.5h1.2L18 12v2z"
                  fill="#ffffff"
                />
                <circle cx="6" cy="16" r="2.2" fill="#ffffff" />
                <circle cx="15" cy="16" r="2.2" fill="#ffffff" />
              </svg>
            </g>
          </g>
        </g>
      )}
      </svg>
    </div>
  )
}
