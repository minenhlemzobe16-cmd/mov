export type Role = 'customer' | 'driver'

export interface Place {
  id: string
  label: string
  address: string
  x: number
  y: number
}

export type VehicleIcon = 'bakkie' | 'van' | 'truck' | 'bigtruck' | 'ev'

export interface VehicleDef {
  id: string
  name: string
  detail: string
  ratePerKm: number
  base: number
  icon: VehicleIcon
  note?: string
  eco?: boolean
}

export interface ItemDef {
  id: string
  label: string
  units: number
  icon: string
}

export interface ExtraDef {
  id: string
  label: string
  price: number
  icon: string
  note?: string
}

export interface JobRequest {
  pickup: Place
  dropoff: Place
  items: { id: string; qty: number }[]
  vehicleId: string
  extras: string[]
  when: 'now' | 'hour' | 'schedule'
  payment: 'cash' | 'card' | 'eft'
  budget: number
  notes: string
  photos: number
}

export interface Quote {
  id: string
  driverId: string
  name: string
  rating: number
  trips: number
  vehicle: string
  plate: string
  price: number
  etaMin: number
  badge?: string
  verified?: boolean
  helpers?: number
  note?: string
  isYou?: boolean
}

export type TripStage =
  | 'accepted'
  | 'enroute'
  | 'arrived'
  | 'loading'
  | 'onway'
  | 'arrivedDest'
  | 'complete'

export interface DriverProfile {
  id: string
  name: string
  rating: number
  trips: number
  vehicle: string
  plate: string
  verified: boolean
  earningsToday: number
  online: boolean
}

export interface ActivityItem {
  id: string
  title: string
  subtitle: string
  amount: number
  status: string
  when: string
}

export interface BidRequest {
  id: string
  from: Place
  to: Place
  items: string[]
  distance: number
  budget: number
  agreedPrice?: number
  size: string
  posted: string
  customer: string
  customerRating: number
}
