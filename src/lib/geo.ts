import { EXTRAS, ITEMS, PLACES, VEHICLES } from './data'
import type { JobRequest, Place } from './types'

export function haversineKm(a: Place, b: Place): number {
  // Map units are treated as ~0.45 km per unit for the Durban coastal area.
  const dx = (a.x - b.x) * 0.45
  const dy = (a.y - b.y) * 0.45
  return Math.sqrt(dx * dx + dy * dy)
}

export function roadDistanceKm(a: Place, b: Place): number {
  return haversineKm(a, b) * 1.3 + 1.4
}

export function fmtZAR(amount: number): string {
  return `R${Math.round(amount).toLocaleString('en-ZA')}`
}

export function fmtDistance(km: number): string {
  return km < 10 ? km.toFixed(1) : Math.round(km).toString()
}

export function nowTime(): string {
  const d = new Date()
  return `${d.getHours().toString().padStart(2, '0')}:${d.getMinutes().toString().padStart(2, '0')}`
}

export function greeting(): string {
  const h = new Date().getHours()
  if (h < 12) return 'Good morning'
  if (h < 17) return 'Good afternoon'
  return 'Good evening'
}

export function totalUnits(request: JobRequest): number {
  return request.items.reduce((sum, i) => {
    const def = ITEMS.find((it) => it.id === i.id)
    return sum + (def ? def.units * i.qty : 0)
  }, 0)
}

export function extrasTotal(request: JobRequest): number {
  return request.extras.reduce((sum, id) => sum + (EXTRAS.find((e) => e.id === id)?.price ?? 0), 0)
}

export interface Estimate {
  distanceKm: number
  units: number
  base: number
  extras: number
  serviceFee: number
  total: number
  min: number
  max: number
  demand: 'low' | 'normal' | 'high'
  demandNote: string
}

export function estimate(request: JobRequest): Estimate {
  const vehicle = VEHICLES.find((v) => v.id === request.vehicleId) ?? VEHICLES[1]
  const distanceKm = roadDistanceKm(request.pickup, request.dropoff)
  const units = totalUnits(request)
  const extras = extrasTotal(request)

  const distanceCost = distanceKm * vehicle.ratePerKm
  const loadCost = units * 38
  const base = vehicle.base + distanceCost + loadCost
  const serviceFee = Math.round(base * 0.12)

  // Demand multiplier: deterministic pseudo-demand from the hour + route distance.
  const h = new Date().getHours()
  const peak = h >= 16 && h <= 19 ? 0.16 : h >= 7 && h <= 9 ? 0.08 : 0
  const distancePush = distanceKm > 25 ? 0.05 : 0
  const demand = peak + distancePush > 0.12 ? 'high' : peak + distancePush > 0.05 ? 'normal' : 'low'
  const mult = 1 + peak + distancePush

  const total = Math.round((base + extras + serviceFee) * mult)
  return {
    distanceKm,
    units,
    base: Math.round(base),
    extras,
    serviceFee,
    total,
    min: Math.round((total * 0.86) / 10) * 10,
    max: Math.round((total * 1.2) / 10) * 10,
    demand,
    demandNote:
      demand === 'high'
        ? 'High demand in your area right now'
        : demand === 'normal'
          ? 'Standard demand in your area'
          : 'Great time to move — prices are low',
  }
}

export function placeById(id: string): Place {
  return PLACES.find((p) => p.id === id) ?? PLACES[0]
}

export function vehicleById(id: string) {
  return VEHICLES.find((v) => v.id === id) ?? VEHICLES[1]
}

export function itemById(id: string) {
  return ITEMS.find((i) => i.id === id)
}

export function extraById(id: string) {
  return EXTRAS.find((e) => e.id === id)
}

export function itemSummary(request: JobRequest): string[] {
  return request.items.map((i) => {
    const def = itemById(i.id)
    return `${def?.label ?? i.id}${i.qty > 1 ? ` ×${i.qty}` : ''}`
  })
}

export function etaLabel(minutes: number): string {
  if (minutes < 1) return 'Less than a minute'
  return `${Math.round(minutes)} min`
}
