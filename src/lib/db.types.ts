export type UserRole = 'customer' | 'driver'

export type JobStatus =
  | 'requested'
  | 'quoted'
  | 'booked'
  | 'enroute'
  | 'arrived'
  | 'loading'
  | 'onway'
  | 'arrived_dest'
  | 'complete'
  | 'cancelled'

export type QuoteStatus = 'pending' | 'accepted' | 'declined' | 'withdrawn'

export type PaymentMethod = 'cash' | 'card' | 'eft'

export interface ProfileRow {
  id: string
  role: UserRole
  full_name: string | null
  phone: string | null
  avatar_url: string | null
  rating: number
  trips_count: number
  vehicle: string | null
  plate: string | null
  verified: boolean
  online: boolean
  earnings_today: number
  created_at: string
}

export interface JobRow {
  id: string
  customer_id: string
  driver_id: string | null
  pickup: PlacePayload
  dropoff: PlacePayload
  items: { id: string; qty: number }[]
  vehicle_id: string
  extras: string[]
  scheduled_for: string | null
  payment_method: PaymentMethod
  budget: number
  notes: string | null
  photos: string[]
  status: JobStatus
  agreed_price: number | null
  tip: number
  distance_km: number | null
  created_at: string
}

export interface PlacePayload {
  id: string
  label: string
  address: string
  x: number
  y: number
}

export interface QuoteRow {
  id: string
  job_id: string
  driver_id: string
  price: number
  eta_minutes: number
  note: string | null
  helpers: number
  status: QuoteStatus
  created_at: string
}

export interface JobEventRow {
  id: number
  job_id: string
  actor_id: string | null
  stage: string
  note: string | null
  created_at: string
}

export interface MessageRow {
  id: string
  job_id: string
  sender_id: string
  body: string
  created_at: string
}

export interface ReviewRow {
  id: string
  job_id: string
  reviewer_id: string
  reviewee_id: string
  rating: number
  comment: string | null
  created_at: string
}
