#!/usr/bin/env bash
# =============================================================
#  MOVO - one-shot project builder
#  Usage:   bash bootstrap-movo.sh [target-folder]
#  Default: creates  ~/movo
# =============================================================
set -e

BOLD="$(printf '\033[1m')"; DIM="$(printf '\033[2m')"; GREEN="$(printf '\033[32m')"
YELLOW="$(printf '\033[33m')"; RED="$(printf '\033[31m')"; NC="$(printf '\033[0m')"

step() { echo "  ${GREEN}$1${NC} ${DIM}$2${NC}"; }
fail() { echo "  ${RED}$1${NC}"; exit 1; }

echo ""
echo "  ${BOLD}MOVO builder${NC} ${DIM}· move anything, like Uber${NC}"
echo "  ------------------------------------------------"
echo ""

# --- 0. check the toolchain -----------------------------------
command -v node >/dev/null 2>&1 || fail "Node.js is not installed. Download Node 20+ from https://nodejs.org and re-run this script."
command -v npm  >/dev/null 2>&1 || fail "npm is not installed (it comes with Node.js)."

NODE_MAJOR="$(node -v | sed 's/v\([0-9]*\).*/\1/')"
if [ "$NODE_MAJOR" -lt 18 ]; then
  fail "Node $(node -v) is too old. You need Node 18+ (Node 20 or 22 is best): https://nodejs.org"
fi
step "[0/5]" "Node $(node -v) + npm $(npm -v) detected"

# --- 1. decide where to build ---------------------------------
TARGET_DIR="${1:-$HOME/movo}"
case "$TARGET_DIR" in
  /*) : ;;
  *)  TARGET_DIR="$(pwd)/$TARGET_DIR" ;;
esac

if [ -d "$TARGET_DIR" ] && [ -n "$(ls -A "$TARGET_DIR" 2>/dev/null)" ]; then
  fail "$TARGET_DIR already exists and is not empty. Move it, delete it, or re-run with a different folder:
       bash bootstrap-movo.sh ~/movo-new"
fi

mkdir -p "$TARGET_DIR"
cd "$TARGET_DIR"
step "[1/5]" "Building in $TARGET_DIR"

mkdir -p "src/lib"
cat > "src/lib/backend.ts" <<'MVOEOF'
import { isDemoMode, supabase } from './supabase'
import * as db from './db'
import type { JobRow, MessageRow, QuoteRow } from './db.types'
import type { JobRequest, Quote } from './types'

export type Unsubscribe = () => void
export type StageName =
  | 'enroute'
  | 'arrived'
  | 'loading'
  | 'onway'
  | 'arrived_dest'
  | 'complete'
  | 'cancelled'

export interface Backend {
  mode: 'demo' | 'live'
  createJob(userId: string, request: JobRequest, distanceKm: number): Promise<string>
  listQuotes(jobId: string): Promise<Quote[]>
  sendQuote(input: {
    jobId: string
    driverId: string
    price: number
    etaMinutes: number
    note?: string
    helpers?: number
  }): Promise<void>
  acceptQuote(quoteId: string): Promise<void>
  setStage(jobId: string, stage: StageName): Promise<void>
  rateJob(jobId: string, revieweeId: string, rating: number, comment?: string): Promise<void>
  listOpenJobs(): Promise<JobRow[]>
  listMessages(jobId: string): Promise<MessageRow[]>
  sendMessage(jobId: string, senderId: string, body: string): Promise<void>
  subscribeQuotes(jobId: string, cb: (quote: Quote) => void): Unsubscribe
  subscribeJob(jobId: string, cb: (job: JobRow) => void): Unsubscribe
  subscribeOpenJobs(cb: (job: JobRow) => void): Unsubscribe
  subscribeMessages(jobId: string, cb: (message: MessageRow) => void): Unsubscribe
}

/* ------------------------------------------------------------------ demo */

const noop: Unsubscribe = () => {}

const demoBackend: Backend = {
  mode: 'demo',
  async createJob() {
    return 'demo-job'
  },
  async listQuotes() {
    return []
  },
  async sendQuote() {},
  async acceptQuote() {},
  async setStage() {},
  async rateJob() {},
  async listOpenJobs() {
    return []
  },
  async listMessages() {
    return []
  },
  async sendMessage() {},
  subscribeQuotes: () => noop,
  subscribeJob: () => noop,
  subscribeOpenJobs: () => noop,
  subscribeMessages: () => noop,
}

/* ------------------------------------------------------------------ live */

function makeChannel(name: string) {
  return supabase.channel(name)
}

const liveBackend: Backend = {
  mode: 'live',

  async createJob(userId, request, distanceKm) {
    const job = await db.createJob(userId, request, distanceKm)
    return job.id
  },

  listQuotes: (jobId) => db.listQuotes(jobId),

  async sendQuote(input) {
    await db.sendQuote(input)
  },

  async acceptQuote(quoteId) {
    await db.acceptQuote(quoteId)
  },

  async setStage(jobId, stage) {
    await db.setJobStage(jobId, stage)
  },

  async rateJob(jobId, revieweeId, rating, comment) {
    await db.rateJob(jobId, revieweeId, rating, comment)
  },

  listOpenJobs: () => db.listOpenJobs(),

  listMessages: (jobId) => db.listMessages(jobId),

  async sendMessage(jobId, senderId, body) {
    await db.sendMessage(jobId, senderId, body)
  },

  subscribeQuotes(jobId, cb) {
    const channel = makeChannel(`quotes:${jobId}`)
    channel.on(
      'postgres_changes',
      {
        event: '*',
        schema: 'public',
        table: 'quotes',
        filter: `job_id=eq.${jobId}`,
      },
      async (payload) => {
        const row = payload.new as QuoteRow
        if (!row?.id) return
        const [quote] = await db.mapQuoteRows([row])
        if (quote) cb(quote)
      },
    )
    channel.subscribe()
    return () => {
      supabase.removeChannel(channel)
    }
  },

  subscribeJob(jobId, cb) {
    const channel = makeChannel(`job:${jobId}`)
    channel.on(
      'postgres_changes',
      {
        event: 'UPDATE',
        schema: 'public',
        table: 'jobs',
        filter: `id=eq.${jobId}`,
      },
      (payload) => {
        const row = payload.new as JobRow
        if (row?.id) cb(row)
      },
    )
    channel.subscribe()
    return () => {
      supabase.removeChannel(channel)
    }
  },

  subscribeOpenJobs(cb) {
    const channel = makeChannel('open-jobs')
    channel.on(
      'postgres_changes',
      { event: 'INSERT', schema: 'public', table: 'jobs' },
      (payload) => {
        const row = payload.new as JobRow
        if (row?.status === 'requested') cb(row)
      },
    )
    channel.subscribe()
    return () => {
      supabase.removeChannel(channel)
    }
  },

  subscribeMessages(jobId, cb) {
    const channel = makeChannel(`messages:${jobId}`)
    channel.on(
      'postgres_changes',
      {
        event: 'INSERT',
        schema: 'public',
        table: 'messages',
        filter: `job_id=eq.${jobId}`,
      },
      (payload) => {
        const row = payload.new as MessageRow
        if (row?.id) cb(row)
      },
    )
    channel.subscribe()
    return () => {
      supabase.removeChannel(channel)
    }
  },
}

export const backend: Backend = isDemoMode ? demoBackend : liveBackend
export const isLive = backend.mode === 'live'

MVOEOF
mkdir -p "src/lib"
cat > "src/lib/data.ts" <<'MVOEOF'
import type {
  ActivityItem,
  DriverProfile,
  ExtraDef,
  ItemDef,
  Place,
  VehicleDef,
} from './types'

export const PLACES: Place[] = [
  { id: 'p1', label: 'Glenwood', address: '42 Musgrave Rd, Glenwood', x: 52, y: 48 },
  { id: 'p2', label: 'Westville', address: '12 Riverside Rd, Westville', x: 38, y: 24 },
  { id: 'p3', label: 'Umhlanga', address: 'Gateway Blvd, Umhlanga', x: 76, y: 14 },
  { id: 'p4', label: 'Berea', address: '177 Cleveland Rd, Berea', x: 47, y: 40 },
  { id: 'p5', label: 'Chatsworth', address: '5 Chatsworth Centre, Chatsworth', x: 64, y: 74 },
  { id: 'p6', label: 'Pinetown', address: '80 Old Main Rd, Pinetown', x: 44, y: 60 },
  { id: 'p7', label: 'Umgeni', address: '2 Protea Rd, Umgeni', x: 68, y: 26 },
  { id: 'p8', label: 'Phoenix', address: '9 Bridge Rd, Phoenix', x: 36, y: 68 },
  { id: 'p9', label: 'Ballito', address: 'Shop 4, Ballito Junction', x: 78, y: 4 },
  { id: 'p10', label: 'Amanzimtoti', address: '3 Marine Rd, Amanzimtoti', x: 74, y: 88 },
  { id: 'p11', label: 'Kloof', address: '46 Main Rd, Kloof', x: 40, y: 54 },
  { id: 'p12', label: 'Verulam', address: '21 Main Rd, Verulam', x: 26, y: 18 },
]

export const VEHICLES: VehicleDef[] = [
  {
    id: 'bakkie',
    name: 'Bakkie',
    detail: 'Double cab · 1.5 t',
    ratePerKm: 3.6,
    base: 130,
    icon: 'bakkie',
    note: 'A few items',
  },
  {
    id: 'van',
    name: 'Panel van',
    detail: '4.2 m · 3 t',
    ratePerKm: 4.4,
    base: 190,
    icon: 'van',
    note: 'Most popular',
  },
  {
    id: 'ev',
    name: 'Eco van',
    detail: 'Electric · 2 t',
    ratePerKm: 4.0,
    base: 175,
    icon: 'ev',
    note: 'Zero emissions',
    eco: true,
  },
  {
    id: 'van8',
    name: '8m truck',
    detail: '8 m · 12 t',
    ratePerKm: 6.8,
    base: 380,
    icon: 'truck',
    note: 'Big loads',
  },
  {
    id: 'truck14',
    name: '14m truck',
    detail: '14 m · 30 t',
    ratePerKm: 9.4,
    base: 640,
    icon: 'bigtruck',
    note: 'Commercial',
  },
]

export const ITEMS: ItemDef[] = [
  { id: 'sofa', label: 'Sofa', units: 3, icon: 'sofa' },
  { id: 'fridge', label: 'Fridge', units: 3, icon: 'fridge' },
  { id: 'washer', label: 'Washer', units: 3, icon: 'washer' },
  { id: 'mattress', label: 'Mattress', units: 2, icon: 'bed' },
  { id: 'desk', label: 'Desk / table', units: 2, icon: 'table' },
  { id: 'tv', label: 'TV', units: 1, icon: 'tv' },
  { id: 'boxes', label: 'Boxes ×10', units: 1, icon: 'boxes' },
  { id: 'rubble', label: 'Rubble load', units: 4, icon: 'rubble' },
  { id: 'garden', label: 'Garden waste', units: 3, icon: 'garden' },
  { id: 'bike', label: 'Bicycle', units: 1, icon: 'bike' },
  { id: 'piano', label: 'Upright piano', units: 6, icon: 'piano' },
  { id: 'safe', label: 'Safe / heavy', units: 4, icon: 'safe' },
]

export const EXTRAS: ExtraDef[] = [
  { id: 'straps', label: 'Straps & handles', price: 50, icon: 'strap' },
  { id: 'blankets', label: 'Blankets', price: 80, icon: 'blanket' },
  { id: 'helpers', label: 'Extra helper', price: 120, icon: 'helper' },
  { id: 'stairs', label: 'Stairs surcharge', price: 90, icon: 'stairs' },
  { id: 'pallet', label: 'Pallet jack', price: 150, icon: 'pallet' },
  { id: 'hoist', label: 'Hoist / stair-lift', price: 220, icon: 'hoist' },
]

export const MOCK_DRIVERS = [
  {
    id: 'd1',
    name: 'Sipho N.',
    rating: 4.94,
    trips: 1240,
    vehicle: '8m truck',
    plate: 'CA 482 921',
    badge: 'Top Rated',
    verified: true,
  },
  {
    id: 'd2',
    name: 'Andile M.',
    rating: 4.88,
    trips: 612,
    vehicle: 'Panel van',
    plate: 'CJ 117 443',
    badge: 'Fast responder',
    verified: true,
  },
  {
    id: 'd3',
    name: 'Riaan V.',
    rating: 5.0,
    trips: 87,
    vehicle: 'Bakkie',
    plate: 'CA 903 118',
    badge: 'New on MOVO',
    verified: true,
  },
  {
    id: 'd4',
    name: 'Zanele K.',
    rating: 4.79,
    trips: 2030,
    vehicle: '14m truck',
    plate: 'CA 220 776',
    badge: 'Commercial pro',
    verified: true,
  },
  {
    id: 'd5',
    name: 'Ethan P.',
    rating: 4.91,
    trips: 455,
    vehicle: 'Eco van',
    plate: 'CJ 660 204',
    badge: 'Eco friendly',
    verified: true,
  },
]

export const YOU_DRIVER: DriverProfile = {
  id: 'me',
  name: 'Thabo M.',
  rating: 4.96,
  trips: 1874,
  vehicle: 'Panel van',
  plate: 'CA 315 774',
  verified: true,
  earningsToday: 1840,
  online: false,
}

export const RECENT_ACTIVITY: ActivityItem[] = [
  {
    id: 'a1',
    title: 'Sofa + fridge move',
    subtitle: 'Glenwood → Westville',
    amount: 620,
    status: 'Completed',
    when: '12 Nov',
  },
  {
    id: 'a2',
    title: 'Rubble removal',
    subtitle: 'Umhlanga → Pinetown',
    amount: 1450,
    status: 'Completed',
    when: '4 Nov',
  },
  {
    id: 'a3',
    title: 'Office boxes',
    subtitle: 'Berea → Umgeni',
    amount: 980,
    status: 'Completed',
    when: '28 Oct',
  },
]

export const NEARBY_REQUESTS = [
  {
    id: 'r1',
    from: 'Glenwood',
    fromAddr: '42 Musgrave Rd, Glenwood',
    to: 'Umhlanga',
    toAddr: 'Gateway Blvd, Umhlanga',
    items: ['Sofa x1', 'Boxes x2'],
    distance: 18.4,
    posted: 'just now',
    budget: 480,
    size: 'Small',
  },
  {
    id: 'r2',
    from: 'Chatsworth',
    fromAddr: '5 Chatsworth Centre',
    to: 'Pinetown',
    toAddr: '80 Old Main Rd, Pinetown',
    items: ['Rubble x3', 'Garden waste x1'],
    distance: 14.2,
    posted: '2 min ago',
    budget: 720,
    size: 'Heavy',
  },
  {
    id: 'r3',
    from: 'Verulam',
    fromAddr: '21 Main Rd, Verulam',
    to: 'Ballito',
    toAddr: 'Ballito Junction',
    items: ['Mattress x1', 'Fridge x1'],
    distance: 46.8,
    posted: '4 min ago',
    budget: 1150,
    size: 'Medium',
  },
]

export const DRIVER_EARNINGS_WEEK = [
  { day: 'Mon', amount: 1420 },
  { day: 'Tue', amount: 2180 },
  { day: 'Wed', amount: 1640 },
  { day: 'Thu', amount: 2460 },
  { day: 'Fri', amount: 2980 },
  { day: 'Sat', amount: 3310 },
  { day: 'Sun', amount: 1840 },
]

MVOEOF
mkdir -p "src/lib"
cat > "src/lib/db.ts" <<'MVOEOF'
import { supabase } from './supabase'
import type {
  JobEventRow,
  JobRow,
  MessageRow,
  PlacePayload,
  ProfileRow,
  QuoteRow,
} from './db.types'
import type { JobRequest, Quote } from './types'

/* ------------------------------------------------------------------ profiles */

export async function getProfile(userId: string): Promise<ProfileRow | null> {
  const { data, error } = await supabase.from('profiles').select('*').eq('id', userId).maybeSingle()
  if (error) throw error
  return (data as ProfileRow) ?? null
}

export async function updateProfile(userId: string, patch: Partial<ProfileRow>) {
  const { error } = await supabase.from('profiles').update(patch).eq('id', userId)
  if (error) throw error
}

export async function fetchProfilesByIds(ids: string[]): Promise<ProfileRow[]> {
  if (ids.length === 0) return []
  const { data, error } = await supabase.from('profiles').select('*').in('id', ids)
  if (error) throw error
  return (data as ProfileRow[]) ?? []
}

/* ---------------------------------------------------------------------- jobs */

export async function createJob(
  customerId: string,
  request: JobRequest,
  distanceKm: number,
): Promise<JobRow> {
  const payload = {
    customer_id: customerId,
    pickup: request.pickup as PlacePayload,
    dropoff: request.dropoff as PlacePayload,
    items: request.items,
    vehicle_id: request.vehicleId,
    extras: request.extras,
    scheduled_for:
      request.when === 'schedule'
        ? new Date(Date.now() + 24 * 3600 * 1000).toISOString()
        : request.when === 'hour'
          ? new Date(Date.now() + 3600 * 1000).toISOString()
          : null,
    payment_method: request.payment,
    budget: request.budget,
    notes: request.notes,
    photos: [],
    distance_km: distanceKm,
    status: 'requested',
  }

  const { data, error } = await supabase.from('jobs').insert(payload).select('*').single()
  if (error) throw error
  return data as JobRow
}

export async function getJob(jobId: string): Promise<JobRow | null> {
  const { data, error } = await supabase.from('jobs').select('*').eq('id', jobId).maybeSingle()
  if (error) throw error
  return (data as JobRow) ?? null
}

export async function listOpenJobs(): Promise<JobRow[]> {
  const { data, error } = await supabase
    .from('jobs')
    .select('*')
    .in('status', ['requested', 'quoted'])
    .order('created_at', { ascending: false })
    .limit(30)
  if (error) throw error
  return (data as JobRow[]) ?? []
}

export async function listJobsForUser(userId: string): Promise<JobRow[]> {
  const { data, error } = await supabase
    .from('jobs')
    .select('*')
    .or(`customer_id.eq.${userId},driver_id.eq.${userId}`)
    .order('created_at', { ascending: false })
    .limit(30)
  if (error) throw error
  return (data as JobRow[]) ?? []
}

/* -------------------------------------------------------------------- quotes */

export async function listQuotes(jobId: string): Promise<Quote[]> {
  const { data, error } = await supabase
    .from('quotes')
    .select('*')
    .eq('job_id', jobId)
    .order('created_at', { ascending: true })
  if (error) throw error
  const rows = (data as QuoteRow[]) ?? []
  return mapQuoteRows(rows)
}

export async function mapQuoteRows(rows: QuoteRow[]): Promise<Quote[]> {
  if (rows.length === 0) return []
  const profiles = await fetchProfilesByIds([...new Set(rows.map((r) => r.driver_id))])
  const byId = new Map(profiles.map((p) => [p.id, p]))
  return rows.map((r) => {
    const p = byId.get(r.driver_id)
    return {
      id: r.id,
      driverId: r.driver_id,
      name: p?.full_name ?? 'MOVO mover',
      rating: Number(p?.rating ?? 5),
      trips: p?.trips_count ?? 0,
      vehicle: p?.vehicle ?? 'Bakkie',
      plate: p?.plate ?? '',
      price: Number(r.price),
      etaMin: r.eta_minutes,
      helpers: r.helpers,
      note: r.note ?? undefined,
      badge: p?.verified ? 'Verified' : undefined,
      verified: p?.verified ?? false,
      isYou: r.driver_id === r.driver_id && false,
    } satisfies Quote
  })
}

export async function sendQuote(input: {
  jobId: string
  driverId: string
  price: number
  etaMinutes: number
  note?: string
  helpers?: number
}) {
  const { error } = await supabase.from('quotes').upsert(
    {
      job_id: input.jobId,
      driver_id: input.driverId,
      price: input.price,
      eta_minutes: input.etaMinutes,
      note: input.note ?? null,
      helpers: input.helpers ?? 0,
      status: 'pending',
    },
    { onConflict: 'job_id,driver_id' },
  )
  if (error) throw error
}

export async function acceptQuote(quoteId: string) {
  const { error } = await supabase.rpc('accept_quote', { p_quote: quoteId })
  if (error) throw error
}

export async function withdrawQuote(quoteId: string) {
  const { error } = await supabase
    .from('quotes')
    .update({ status: 'withdrawn' })
    .eq('id', quoteId)
  if (error) throw error
}

/* --------------------------------------------------------------------- trip */

export async function setJobStage(jobId: string, stage: string) {
  const { error } = await supabase.rpc('set_job_stage', { p_job: jobId, p_stage: stage })
  if (error) throw error
}

export async function listJobEvents(jobId: string): Promise<JobEventRow[]> {
  const { data, error } = await supabase
    .from('job_events')
    .select('*')
    .eq('job_id', jobId)
    .order('created_at', { ascending: true })
  if (error) throw error
  return (data as JobEventRow[]) ?? []
}

export async function rateJob(
  jobId: string,
  revieweeId: string,
  rating: number,
  comment?: string,
) {
  const { error } = await supabase.rpc('rate_job', {
    p_job: jobId,
    p_reviewee: revieweeId,
    p_rating: rating,
    p_comment: comment ?? null,
  })
  if (error) throw error
}

/* ----------------------------------------------------------------- messages */

export async function listMessages(jobId: string): Promise<MessageRow[]> {
  const { data, error } = await supabase
    .from('messages')
    .select('*')
    .eq('job_id', jobId)
    .order('created_at', { ascending: true })
  if (error) throw error
  return (data as MessageRow[]) ?? []
}

export async function sendMessage(jobId: string, senderId: string, body: string) {
  const { error } = await supabase
    .from('messages')
    .insert({ job_id: jobId, sender_id: senderId, body })
  if (error) throw error
}

/* ------------------------------------------------------------------ storage */

export async function uploadJobPhoto(file: File, userId: string): Promise<string> {
  const path = `${userId}/${Date.now()}-${file.name.replace(/[^a-zA-Z0-9._-]/g, '_')}`
  const { error } = await supabase.storage.from('job-photos').upload(path, file)
  if (error) throw error
  const { data } = supabase.storage.from('job-photos').getPublicUrl(path)
  return data.publicUrl
}

MVOEOF
mkdir -p "src/lib"
cat > "src/lib/db.types.ts" <<'MVOEOF'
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

MVOEOF
mkdir -p "src/lib"
cat > "src/lib/flow.ts" <<'MVOEOF'
import type { TripStage } from './types'

export const STAGE_ORDER: TripStage[] = [
  'accepted',
  'enroute',
  'arrived',
  'loading',
  'onway',
  'arrivedDest',
  'complete',
]

export const STAGE_INFO: Record<
  TripStage,
  { customer: string; driver: string; short: string; progress: number }
> = {
  accepted: {
    customer: 'Booking confirmed',
    driver: 'New job accepted',
    short: 'Confirmed',
    progress: 0,
  },
  enroute: {
    customer: 'is on the way to your pickup',
    driver: 'Drive to pickup',
    short: 'On the way',
    progress: 0.08,
  },
  arrived: {
    customer: 'has arrived at your pickup',
    driver: 'Arrived at pickup',
    short: 'Arrived',
    progress: 0.16,
  },
  loading: {
    customer: 'is loading your items',
    driver: 'Load & secure items',
    short: 'Loading',
    progress: 0.22,
  },
  onway: {
    customer: 'is driving to your drop-off',
    driver: 'Drive to drop-off',
    short: 'On the way',
    progress: 0.55,
  },
  arrivedDest: {
    customer: 'has arrived at your drop-off',
    driver: 'Unload items',
    short: 'Arrived',
    progress: 0.95,
  },
  complete: {
    customer: 'has completed your move',
    driver: 'Job complete',
    short: 'Complete',
    progress: 1,
  },
}

export function stageIndex(s: TripStage) {
  return STAGE_ORDER.indexOf(s)
}

export function nextStage(s: TripStage): TripStage {
  const i = stageIndex(s)
  return STAGE_ORDER[Math.min(i + 1, STAGE_ORDER.length - 1)]
}

MVOEOF
mkdir -p "src/lib"
cat > "src/lib/geo.ts" <<'MVOEOF'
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

MVOEOF
mkdir -p "src/lib"
cat > "src/lib/supabase.ts" <<'MVOEOF'
import { createClient } from '@supabase/supabase-js'

const url = (import.meta.env.VITE_SUPABASE_URL ?? '').trim()
const anonKey = (import.meta.env.VITE_SUPABASE_ANON_KEY ?? '').trim()

/** True when real Supabase credentials are present in .env.local */
export const isSupabaseConfigured = url.length > 0 && anonKey.length > 0

/** Set VITE_DEMO_MODE=true to run fully offline with fake data. */
export const isDemoMode = import.meta.env.VITE_DEMO_MODE === 'true' || !isSupabaseConfigured

export const supabase = createClient(
  url || 'https://demo.supabase.co',
  anonKey || 'demo-anon-key',
  {
    auth: {
      persistSession: true,
      autoRefreshToken: true,
      detectSessionInUrl: true,
      flowType: 'implicit',
    },
  },
)

MVOEOF
mkdir -p "src/lib"
cat > "src/lib/types.ts" <<'MVOEOF'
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

MVOEOF
mkdir -p "src"
cat > "src/vite-env.d.ts" <<'MVOEOF'
/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_SUPABASE_URL?: string
  readonly VITE_SUPABASE_ANON_KEY?: string
  readonly VITE_DEMO_MODE?: string
}

interface ImportMeta {
  readonly env: ImportMetaEnv
}

MVOEOF
mkdir -p "src"
cat > "src/App.tsx" <<'MVOEOF'
import { useEffect, useState } from 'react'
import { BatteryMedium, Signal, Wifi } from 'lucide-react'
import { StoreProvider, useStore } from './store'
import { AuthProvider, useAuth } from './hooks/useAuth'
import { CustomerApp } from './screens/CustomerApp'
import { DriverApp } from './screens/DriverApp'
import { AuthScreen } from './screens/AuthScreen'
import { Toast } from './components/UI'
import { isLive } from './lib/backend'

function StatusBar({ dark = false }: { dark?: boolean }) {
  const [time, setTime] = useState(() =>
    new Date().toLocaleTimeString('en-ZA', { hour: '2-digit', minute: '2-digit', hour12: false }),
  )
  useEffect(() => {
    const t = setInterval(() => {
      setTime(
        new Date().toLocaleTimeString('en-ZA', {
          hour: '2-digit',
          minute: '2-digit',
          hour12: false,
        }),
      )
    }, 20000)
    return () => clearInterval(t)
  }, [])
  return (
    <div
      className={`flex h-9 shrink-0 items-center justify-between px-6 text-[12.5px] font-semibold ${
        dark ? 'text-white' : 'text-ink'
      }`}
    >
      <span className="tnum">{time}</span>
      <span className="flex items-center gap-1.5 opacity-90">
        <Signal size={13} strokeWidth={2.6} />
        <Wifi size={13} strokeWidth={2.6} />
        <BatteryMedium size={15} strokeWidth={2.2} />
      </span>
    </div>
  )
}

function RoleToggle({ compact }: { compact?: boolean }) {
  const { role, setRole } = useStore()
  return (
    <div
      className={`inline-flex rounded-full p-1 ${
        compact ? 'bg-white/10 backdrop-blur' : 'bg-white/10 backdrop-blur'
      }`}
    >
      {(['customer', 'driver'] as const).map((r) => (
        <button
          key={r}
          onClick={() => setRole(r)}
          className={`rounded-full font-bold transition-all ${
            compact ? 'px-3 py-1.5 text-[11.5px]' : 'px-5 py-2.5 text-[13.5px]'
          } ${role === r ? 'bg-white text-ink shadow-md' : 'text-white/70'}`}
        >
          {r === 'customer' ? (compact ? 'Customer' : 'I need to move') : compact ? 'Driver' : "I'm a driver"}
        </button>
      ))}
    </div>
  )
}

function Shell() {
  const { role, toast, showToast } = useStore()
  const { user, loading } = useAuth()

  const needAuth = isLive && !loading && !user

  useEffect(() => {
    if (!toast) return
    const t = setTimeout(() => showToast(null), 2600)
    return () => clearTimeout(t)
  }, [toast, showToast])

  return (
    <div className="flex h-full w-full flex-col items-center justify-center gap-3 overflow-hidden bg-[radial-gradient(120%_120%_at_20%_0%,#123a80_0%,#0a2352_45%,#061530_100%)] p-0 sm:flex-row sm:p-6">
      {/* desktop side panel */}
      <div className="mr-14 hidden max-w-sm text-white lg:block">
        <div className="mb-7 flex items-center gap-2.5">
          <div className="flex h-11 w-11 items-center justify-center rounded-2xl bg-white text-[17px] font-black tracking-tighter text-brand-700 shadow-lg">
            M
          </div>
          <div>
            <p className="text-[26px] leading-none font-black tracking-tighter">MOVO</p>
            <p className="text-[12px] font-medium text-white/60">Move anything. Like Uber.</p>
          </div>
        </div>
        <h1 className="text-[34px] leading-[1.1] font-black tracking-tight">
          Furniture, rubble,
          <br />
          hardware — <span className="text-brand-300">on demand.</span>
        </h1>
        <p className="mt-4 text-[15px] leading-relaxed text-white/70">
          Request a bakkie, van or truck. Nearby drivers send their own price. You compare, you
          choose. Exactly how Uber works — just for moving heavy things.
        </p>
        <ul className="mt-7 space-y-3 text-[14px] text-white/80">
          {[
            'Set your own budget — drivers bid against it',
            'Live tracking from pickup to drop-off',
            'Condition photos + secure loading, built in',
            'Ratings, verification and insured moves',
          ].map((t) => (
            <li key={t} className="flex items-start gap-2.5">
              <span className="mt-[7px] h-1.5 w-1.5 shrink-0 rounded-full bg-brand-300" />
              {t}
            </li>
          ))}
        </ul>
        <div className="mt-9">
          <RoleToggle />
        </div>
        <p className="mt-3 text-[12px] text-white/45">
          Switch anytime — the two sides talk to each other.
        </p>
      </div>

      <div className="flex min-h-0 w-full flex-1 flex-col items-center justify-center sm:w-auto sm:flex-none">
        {/* compact header for small screens */}
        <div className="w-full px-4 py-2.5 lg:hidden">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-2 text-white">
              <span className="flex h-7 w-7 items-center justify-center rounded-lg bg-white text-[13px] font-black text-brand-700">
                M
              </span>
              <span className="text-[15px] font-black tracking-tighter">MOVO</span>
            </div>
            <RoleToggle compact />
          </div>
          <p className="mt-1 text-center text-[10.5px] font-medium text-white/45">
            Demo — both sides share the same live job
          </p>
        </div>

        {/* phone */}
        <div className="phone-shell relative flex min-h-0 w-full flex-1 flex-col overflow-hidden sm:h-[844px] sm:w-[392px] sm:flex-none sm:rounded-[46px] sm:p-2.5 sm:shadow-[0_40px_90px_-20px_rgba(0,0,0,0.65)]">
          <div className="phone-screen relative flex h-full w-full flex-col overflow-hidden bg-white sm:rounded-[34px]">
            <StatusBar dark={false} />
            {needAuth ? (
              <AuthScreen />
            ) : role === 'customer' ? (
              <CustomerApp />
            ) : (
              <DriverApp />
            )}
            <Toast message={toast} />
          </div>
        </div>
      </div>
    </div>
  )
}

export default function App() {
  return (
    <AuthProvider>
      <StoreProvider>
        <Shell />
      </StoreProvider>
    </AuthProvider>
  )
}

MVOEOF
mkdir -p "src/components"
cat > "src/components/BottomNav.tsx" <<'MVOEOF'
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

MVOEOF
mkdir -p "src/components"
cat > "src/components/MapCanvas.tsx" <<'MVOEOF'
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

MVOEOF
mkdir -p "src/components"
cat > "src/components/PlacePicker.tsx" <<'MVOEOF'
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

MVOEOF
mkdir -p "src/components"
cat > "src/components/UI.tsx" <<'MVOEOF'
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

MVOEOF
mkdir -p "src/hooks"
cat > "src/hooks/useAuth.tsx" <<'MVOEOF'
import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from 'react'
import type { Session, User } from '@supabase/supabase-js'
import { isDemoMode, supabase } from '../lib/supabase'
import { getProfile, updateProfile } from '../lib/db'
import type { ProfileRow, UserRole } from '../lib/db.types'

interface AuthValue {
  user: User | null
  session: Session | null
  profile: ProfileRow | null
  loading: boolean
  signUp: (input: {
    email: string
    password: string
    fullName: string
    role: UserRole
    vehicle?: string
    plate?: string
  }) => Promise<void>
  signIn: (email: string, password: string) => Promise<void>
  signOut: () => Promise<void>
  refreshProfile: () => Promise<void>
  setOnline: (online: boolean) => Promise<void>
}

const AuthContext = createContext<AuthValue | null>(null)

export function AuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<Session | null>(null)
  const [profile, setProfile] = useState<ProfileRow | null>(null)
  const [loading, setLoading] = useState(!isDemoMode)

  const loadProfile = useCallback(async (userId: string) => {
    const p = await getProfile(userId)
    setProfile(p)
  }, [])

  useEffect(() => {
    if (isDemoMode) {
      setLoading(false)
      return
    }
    let active = true
    supabase.auth.getSession().then(async ({ data }) => {
      if (!active) return
      setSession(data.session)
      if (data.session?.user) await loadProfile(data.session.user.id)
      setLoading(false)
    })

    const {
      data: { subscription },
    } = supabase.auth.onAuthStateChange(async (_event, nextSession) => {
      setSession(nextSession)
      if (nextSession?.user) await loadProfile(nextSession.user.id)
      else setProfile(null)
      setLoading(false)
    })

    return () => {
      active = false
      subscription.unsubscribe()
    }
  }, [loadProfile])

  const signUp = useCallback<AuthValue['signUp']>(
    async ({ email, password, fullName, role, vehicle, plate }) => {
      const { data, error } = await supabase.auth.signUp({
        email,
        password,
        options: {
          data: { full_name: fullName, role, vehicle, plate },
        },
      })
      if (error) throw error
      if (data.user) await loadProfile(data.user.id)
    },
    [loadProfile],
  )

  const signIn = useCallback<AuthValue['signIn']>(async (email, password) => {
    const { error } = await supabase.auth.signInWithPassword({ email, password })
    if (error) throw error
  }, [])

  const signOut = useCallback(async () => {
    await supabase.auth.signOut()
    setProfile(null)
  }, [])

  const refreshProfile = useCallback(async () => {
    if (session?.user) await loadProfile(session.user.id)
  }, [session, loadProfile])

  const setOnline = useCallback(
    async (online: boolean) => {
      if (!session?.user) return
      await updateProfile(session.user.id, { online })
      await loadProfile(session.user.id)
    },
    [session, loadProfile],
  )

  const value = useMemo<AuthValue>(
    () => ({
      user: session?.user ?? null,
      session,
      profile,
      loading,
      signUp,
      signIn,
      signOut,
      refreshProfile,
      setOnline,
    }),
    [session, profile, loading, signUp, signIn, signOut, refreshProfile, setOnline],
  )

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>
}

export function useAuth() {
  const ctx = useContext(AuthContext)
  if (!ctx) throw new Error('useAuth must be used inside AuthProvider')
  return ctx
}

MVOEOF
mkdir -p "src"
cat > "src/main.tsx" <<'MVOEOF'
import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import './index.css'
import App from './App.tsx'

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <App />
  </StrictMode>,
)

MVOEOF
mkdir -p "src/screens"
cat > "src/screens/AuthScreen.tsx" <<'MVOEOF'
import { useState } from 'react'
import { ArrowLeft, ArrowRight, Check, Eye, EyeOff, Lock, Mail, User } from 'lucide-react'
import { Button, cn } from '../components/UI'
import { useAuth } from '../hooks/useAuth'
import type { UserRole } from '../lib/db.types'

export function AuthScreen() {
  const { signIn, signUp } = useAuth()
  const [mode, setMode] = useState<'signin' | 'signup'>('signup')
  const [role, setRole] = useState<UserRole>('customer')
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [fullName, setFullName] = useState('')
  const [vehicle, setVehicle] = useState('Panel van')
  const [plate, setPlate] = useState('')
  const [showPass, setShowPass] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const [done, setDone] = useState(false)

  const submit = async () => {
    setError(null)
    setBusy(true)
    try {
      if (mode === 'signup') {
        await signUp({ email, password, fullName, role, vehicle, plate })
      } else {
        await signIn(email, password)
      }
      setDone(true)
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Something went wrong')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto px-5 pt-4">
        <div className="flex items-center gap-2.5">
          <div className="flex h-10 w-10 items-center justify-center rounded-2xl bg-brand-600 text-[17px] font-black text-white shadow-[0_8px_18px_-8px_rgba(11,95,214,1)]">
            M
          </div>
          <div>
            <p className="text-[20px] leading-none font-black tracking-tighter">MOVO</p>
            <p className="text-[11px] text-muted">Move anything. Like Uber.</p>
          </div>
        </div>

        <h1 className="mt-7 text-[26px] leading-tight font-black tracking-tight">
          {mode === 'signup' ? 'Create your account' : 'Welcome back'}
        </h1>
        <p className="mt-1 text-[13.5px] text-muted">
          {mode === 'signup'
            ? 'One account, two sides — you can move things and drive for MOVO.'
            : 'Sign in to keep moving.'}
        </p>

        {done ? (
          <div className="mt-8 rounded-2xl bg-brand-50 p-5 text-center">
            <span className="mx-auto flex h-12 w-12 items-center justify-center rounded-full bg-brand-600 text-white">
              <Check size={24} strokeWidth={3} />
            </span>
            <p className="mt-3 text-[15px] font-bold">Check your email</p>
            <p className="mt-1 text-[12.5px] text-muted">
              If email confirmation is on, confirm your address, then sign in.
            </p>
            <Button
              full
              className="mt-4"
              variant="soft"
              onClick={() => {
                setDone(false)
                setMode('signin')
              }}
            >
              Go to sign in
            </Button>
          </div>
        ) : (
          <>
            {mode === 'signup' && (
              <div className="mt-5">
                <p className="mb-2 text-[12.5px] font-bold text-muted">I want to</p>
                <div className="grid grid-cols-2 gap-2">
                  {(
                    [
                      ['customer', 'Move things', 'Request a truck or van'],
                      ['driver', 'Drive & earn', 'Bid on local jobs'],
                    ] as [UserRole, string, string][]
                  ).map(([value, title, sub]) => (
                    <button
                      key={value}
                      onClick={() => setRole(value)}
                      className={cn(
                        'press rounded-2xl border p-3 text-left',
                        role === value
                          ? 'border-brand-600 bg-brand-50 shadow-[0_8px_20px_-14px_rgba(11,95,214,1)]'
                          : 'border-line bg-white',
                      )}
                    >
                      <span
                        className={cn(
                          'block text-[13.5px] font-bold',
                          role === value ? 'text-brand-800' : 'text-ink',
                        )}
                      >
                        {title}
                      </span>
                      <span className="block text-[11px] text-muted">{sub}</span>
                    </button>
                  ))}
                </div>
              </div>
            )}

            {mode === 'signup' && (
              <Field
                icon={<User size={15} />}
                value={fullName}
                onChange={setFullName}
                placeholder="Full name"
              />
            )}

            <Field
              icon={<Mail size={15} />}
              value={email}
              onChange={setEmail}
              placeholder="you@email.com"
              type="email"
            />

            <div className="relative">
              <Lock size={15} className="absolute top-1/2 left-3 -translate-y-1/2 text-slate-400" />
              <input
                type={showPass ? 'text' : 'password'}
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="Password (min 6 characters)"
                className="input-field pl-9 pr-10"
              />
              <button
                onClick={() => setShowPass((s) => !s)}
                className="absolute top-1/2 right-3 -translate-y-1/2 text-slate-400"
                aria-label={showPass ? 'Hide password' : 'Show password'}
              >
                {showPass ? <EyeOff size={16} /> : <Eye size={16} />}
              </button>
            </div>

            {mode === 'signup' && role === 'driver' && (
              <div className="grid grid-cols-2 gap-2">
                <div>
                  <label className="mb-1 block text-[11.5px] font-bold text-muted">Vehicle</label>
                  <select
                    value={vehicle}
                    onChange={(e) => setVehicle(e.target.value)}
                    className="input-field appearance-none"
                  >
                    <option>Bakkie</option>
                    <option>Panel van</option>
                    <option>Eco van</option>
                    <option>8m truck</option>
                    <option>14m truck</option>
                  </select>
                </div>
                <div>
                  <label className="mb-1 block text-[11.5px] font-bold text-muted">Registration</label>
                  <input
                    value={plate}
                    onChange={(e) => setPlate(e.target.value.toUpperCase())}
                    placeholder="CA 123 456"
                    className="input-field"
                  />
                </div>
              </div>
            )}

            {error && (
              <p className="mt-3 rounded-xl bg-coral/10 px-3 py-2 text-[12.5px] font-semibold text-coral">
                {error}
              </p>
            )}

            <Button full size="lg" className="mt-4" disabled={busy} onClick={submit}>
              {busy ? 'Please wait…' : mode === 'signup' ? 'Create account' : 'Sign in'}
            </Button>

            <button
              onClick={() => {
                setMode(mode === 'signup' ? 'signin' : 'signup')
                setError(null)
              }}
              className="press mt-3 flex w-full items-center justify-center gap-1 text-[13px] font-bold text-brand-600"
            >
              {mode === 'signup' ? (
                'Already have an account? Sign in'
              ) : (
                <>
                  <ArrowLeft size={14} /> New here? Create an account
                </>
              )}
            </button>

            <p className="mt-4 text-center text-[11px] leading-relaxed text-slate-400">
              By continuing you agree to MOVO&apos;s terms. Movers are ID-checked and every trip is
              insured.
            </p>
          </>
        )}
      </div>

      <div className="safe-b shrink-0 border-t border-line bg-white px-5 py-3">
        <p className="flex items-center justify-center gap-1.5 text-[11.5px] text-muted">
          <ArrowRight size={12} /> New accounts sign in instantly after email confirmation
        </p>
      </div>
    </div>
  )
}

function Field({
  icon,
  value,
  onChange,
  placeholder,
  type = 'text',
}: {
  icon: React.ReactNode
  value: string
  onChange: (v: string) => void
  placeholder: string
  type?: string
}) {
  return (
    <div className="relative mt-3">
      <span className="absolute top-1/2 left-3 -translate-y-1/2 text-slate-400">{icon}</span>
      <input
        type={type}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        placeholder={placeholder}
        className="input-field pl-9"
      />
    </div>
  )
}

MVOEOF
mkdir -p "src/screens"
cat > "src/screens/CustomerApp.tsx" <<'MVOEOF'
import { useStore } from '../store'
import { CustomerComplete } from './CustomerComplete'
import { CustomerHome } from './CustomerHome'
import { CustomerOffers } from './CustomerOffers'
import { CustomerRequest } from './CustomerRequest'
import { CustomerTracking } from './CustomerTracking'

export function CustomerApp() {
  const { custStep } = useStore()

  switch (custStep) {
    case 'request':
      return <CustomerRequest />
    case 'offers':
      return <CustomerOffers />
    case 'tracking':
      return <CustomerTracking />
    case 'complete':
      return <CustomerComplete />
    default:
      return <CustomerHome />
  }
}

MVOEOF
mkdir -p "src/screens"
cat > "src/screens/CustomerComplete.tsx" <<'MVOEOF'
import { useMemo, useState } from 'react'
import { Check, ChevronRight, Home, Receipt, Share2, Star } from 'lucide-react'
import { Avatar, Badge, Button, Row, Stars, cn } from '../components/UI'
import { estimate, fmtZAR } from '../lib/geo'
import { useStore } from '../store'

const TIPS = [0, 50, 100, 150]

export function CustomerComplete() {
  const { request, selected, rating, setRating, tip, setTip, setCustStep, resetTrip, showToast, rateDriver } =
    useStore()
  const [rated, setRated] = useState(false)
  const receiptNo = useMemo(() => `#${Math.floor(Math.random() * 9000 + 1000)}`, [])
  const est = estimate(request)
  const price = selected?.price ?? est.total
  const total = price + tip

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto px-5">
        {/* success */}
        <div className="flex flex-col items-center pt-6 text-center">
          <div className="relative flex h-20 w-20 items-center justify-center rounded-full bg-brand-50">
            <span className="absolute inset-0 animate-pulse-ring rounded-full bg-brand-200/60" />
            <span className="flex h-14 w-14 items-center justify-center rounded-full bg-brand-600 text-white shadow-[0_12px_26px_-12px_rgba(11,95,214,1)]">
              <Check size={30} strokeWidth={3} />
            </span>
          </div>
          <h1 className="mt-4 text-[25px] font-black tracking-tight">Move complete 🎉</h1>
          <p className="mt-1 text-[13.5px] text-muted">
            {request.pickup.label} → {request.dropoff.label} · {est.distanceKm.toFixed(1)} km
          </p>
        </div>

        {/* driver + rating */}
        <div className="card mt-5 p-4">
          <div className="flex items-center gap-3">
            <Avatar name={selected?.name ?? 'Sipho N.'} size={48} />
            <div className="flex-1">
              <p className="text-[15px] font-bold">{selected?.name ?? 'Sipho N.'}</p>
              <p className="text-[12px] text-muted">
                {selected?.vehicle ?? '8m truck'} · {selected?.plate ?? 'CA 482 921'}
              </p>
            </div>
            <Badge tone="mint">Verified</Badge>
          </div>

          <div className="mt-4 border-t border-line pt-4 text-center">
            <p className="text-[13px] font-bold text-ink">How was your move?</p>
            <div className="mt-2 flex justify-center">
              <Stars
                value={rating}
                size={30}
                onChange={(v) => {
                  setRating(v)
                  setRated(true)
                  void rateDriver(v)
                }}
              />
            </div>
            <p className="mt-1.5 text-[12px] text-muted">
              {rated
                ? 'Thanks! Your rating helps keep MOVO safe.'
                : 'Tap to rate your mover'}
            </p>
          </div>
        </div>

        {/* tip */}
        <div className="card mt-3 p-4">
          <div className="flex items-center justify-between">
            <p className="text-[13.5px] font-bold">Add a tip</p>
            <p className="text-[11.5px] text-muted">100% goes to the driver</p>
          </div>
          <div className="mt-2.5 flex gap-2">
            {TIPS.map((t) => (
              <button
                key={t}
                onClick={() => setTip(t)}
                className={cn(
                  'press flex-1 rounded-xl border py-2.5 text-[13px] font-bold',
                  tip === t
                    ? 'border-brand-600 bg-brand-600 text-white'
                    : 'border-line bg-white text-ink-2',
                )}
              >
                {t === 0 ? 'No tip' : fmtZAR(t)}
              </button>
            ))}
          </div>
        </div>

        {/* receipt */}
        <div className="card-soft mt-3 divide-y divide-line">
          <div className="flex items-center gap-2 px-3.5 pt-3 pb-1.5">
            <Receipt size={15} className="text-brand-600" />
            <p className="text-[13px] font-bold">Receipt</p>
            <span className="ml-auto text-[11.5px] text-muted">{receiptNo}</span>
          </div>
          <Row label="Move price" value={fmtZAR(price)} />
          <Row label="Extras" value={fmtZAR(est.extras)} />
          <Row label="Service fee" value="Included" />
          <Row label="Driver tip" value={fmtZAR(tip)} />
          <div className="px-3.5 py-3">
            <div className="flex items-center justify-between">
              <span className="text-[15px] font-black">Total</span>
              <span className="tnum text-[19px] font-black text-brand-700">{fmtZAR(total)}</span>
            </div>
            <p className="mt-1 text-right text-[11px] text-muted capitalize">
              Paid by {request.payment}
            </p>
          </div>
        </div>

        <div className="mt-3 grid grid-cols-2 gap-2">
          <Button variant="outline" onClick={() => showToast('Receipt shared')} icon={<Share2 size={15} />}>
            Share
          </Button>
          <Button variant="outline" onClick={() => showToast('Invoice downloading…')} icon={<Receipt size={15} />}>
            Invoice
          </Button>
        </div>

        <div className="mt-4 space-y-2">
          <Button
            full
            size="lg"
            onClick={() => {
              resetTrip()
              setCustStep('home')
            }}
            icon={<Home size={16} />}
          >
            Back to home
          </Button>
          <button
            onClick={() => showToast('We will find you a new mover in seconds')}
            className="press flex w-full items-center justify-center gap-1 py-1 text-[13px] font-bold text-brand-600"
          >
            Book another move <ChevronRight size={14} />
          </button>
        </div>

        <div className="mt-6 flex items-center justify-center gap-1.5 text-[11.5px] text-slate-400">
          <Star size={12} className="fill-amber text-amber" /> MOVO · Move anything, like Uber
        </div>
        <div className="h-5" />
      </div>
    </div>
  )
}

MVOEOF
mkdir -p "src/screens"
cat > "src/screens/CustomerHome.tsx" <<'MVOEOF'
import { useState } from 'react'
import {
  Bell,
  ChevronRight,
  Clock,
  Headphones,
  History,
  Home as HomeIcon,
  MessageCircle,
  Plus,
  ShieldCheck,
  Sparkles,
  Star,
  User,
  Wallet,
  Zap,
} from 'lucide-react'
import { BottomNav } from '../components/BottomNav'
import { PlacePicker } from '../components/PlacePicker'
import {
  Avatar,
  Badge,
  Button,
  ItemIcon,
  Row,
  Stars,
} from '../components/UI'
import { RECENT_ACTIVITY } from '../lib/data'
import { estimate, fmtZAR, greeting } from '../lib/geo'
import { useStore } from '../store'
import type { Place } from '../lib/types'

const QUICK_ITEMS = [
  { id: 'sofa', label: 'Sofa', icon: 'sofa' },
  { id: 'fridge', label: 'Fridge', icon: 'fridge' },
  { id: 'rubble', label: 'Rubble', icon: 'rubble' },
  { id: 'boxes', label: 'Boxes', icon: 'boxes' },
  { id: 'mattress', label: 'Mattress', icon: 'bed' },
  { id: 'garden', label: 'Garden waste', icon: 'garden' },
]

export function CustomerHome() {
  const { request, updateRequest, setCustStep, custTab, setCustTab, showToast } = useStore()
  const [picker, setPicker] = useState<'from' | 'to' | null>(null)
  const est = estimate(request)

  const pickQuick = (id: string) => {
    updateRequest({ items: [{ id, qty: 1 }] })
    setCustStep('request')
  }

  if (custTab === 'activity') return <CustomerActivity />
  if (custTab === 'messages') return <CustomerMessages />
  if (custTab === 'account') return <CustomerAccount />

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto bg-gradient-to-b from-brand-50 via-white to-white">
        {/* header */}
        <div className="flex items-center justify-between px-5 pt-1 pb-4">
          <div className="flex items-center gap-2">
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-brand-600 text-[15px] font-black text-white shadow-[0_6px_14px_-6px_rgba(11,95,214,0.9)]">
              M
            </div>
            <span className="text-[19px] font-black tracking-tighter text-ink">MOVO</span>
          </div>
          <div className="flex items-center gap-2">
            <button
              onClick={() => showToast('No new alerts')}
              className="press relative flex h-9 w-9 items-center justify-center rounded-full bg-white text-ink shadow-[0_2px_10px_rgba(8,31,65,0.08)]"
            >
              <Bell size={17} />
              <span className="absolute top-1.5 right-2 h-2 w-2 rounded-full bg-coral" />
            </button>
            <Avatar name="Thabo Nkosi" size={36} />
          </div>
        </div>

        {/* hero */}
        <div className="px-5">
          <h1 className="text-[27px] leading-tight font-black tracking-tight text-ink">
            {greeting()}, Thabo
          </h1>
          <p className="mt-1 text-[14px] text-muted">
            Need a truck? We&apos;ll bring the muscle.
          </p>

          {/* search card */}
          <div className="card mt-4 overflow-hidden p-1.5">
            <button
              onClick={() => setPicker('from')}
              className="press flex w-full items-center gap-3 rounded-2xl px-3 py-2.5 text-left hover:bg-brand-50/60"
            >
              <span className="h-3.5 w-3.5 shrink-0 rounded-[4px] border-[3px] border-brand-600 bg-white" />
              <span className="min-w-0 flex-1">
                <span className="block text-[10.5px] font-bold tracking-[0.12em] text-muted uppercase">
                  Pickup
                </span>
                <span className="block truncate text-[14.5px] font-semibold text-ink">
                  {request.pickup.address}
                </span>
              </span>
            </button>
            <div className="mx-4 h-3 border-l-2 border-dashed border-line" />
            <button
              onClick={() => setPicker('to')}
              className="press flex w-full items-center gap-3 rounded-2xl px-3 py-2.5 text-left hover:bg-brand-50/60"
            >
              <span className="h-3.5 w-3.5 shrink-0 rounded-[4px] bg-ink" />
              <span className="min-w-0 flex-1">
                <span className="block text-[10.5px] font-bold tracking-[0.12em] text-muted uppercase">
                  Drop-off
                </span>
                <span className="block truncate text-[14.5px] font-semibold text-ink">
                  {request.dropoff.address}
                </span>
              </span>
            </button>
          </div>

          <Button
            full
            size="lg"
            className="mt-3"
            onClick={() => setCustStep('request')}
            icon={<Sparkles size={17} />}
          >
            Get mover quotes
          </Button>

          <div className="mt-2.5 flex items-center justify-center gap-1.5 text-[11.5px] font-semibold text-muted">
            <Zap size={12} className="text-amber" />
            Est. {fmtZAR(est.total)} · {est.distanceKm.toFixed(1)} km ·{' '}
            {est.demand === 'high' ? 'high demand' : 'good prices now'}
          </div>

          {/* quick items */}
          <div className="mt-6 mb-2 flex items-center justify-between">
            <h2 className="text-[15px] font-bold tracking-tight">What are you moving?</h2>
            <button
              onClick={() => setCustStep('request')}
              className="press flex items-center gap-0.5 text-[12.5px] font-bold text-brand-600"
            >
              All items <ChevronRight size={14} />
            </button>
          </div>
          <div className="scroll-x no-scrollbar -mx-5 px-5">
            {QUICK_ITEMS.map((q) => (
              <button
                key={q.id}
                onClick={() => pickQuick(q.id)}
                className="press flex w-[86px] shrink-0 flex-col items-center gap-2 rounded-2xl border border-line bg-white py-3 shadow-[0_2px_10px_rgba(8,31,65,0.05)]"
              >
                <span className="flex h-10 w-10 items-center justify-center rounded-xl bg-brand-50 text-brand-600">
                  <ItemIcon icon={q.icon} />
                </span>
                <span className="text-[11.5px] font-bold text-ink-2">{q.label}</span>
              </button>
            ))}
          </div>

          {/* promo */}
          <div className="relative mt-6 overflow-hidden rounded-2xl bg-gradient-to-br from-brand-700 via-brand-600 to-brand-500 p-4 text-white shadow-[0_14px_30px_-16px_rgba(11,95,214,0.9)]">
            <div className="absolute -top-10 -right-6 h-28 w-28 rounded-full bg-white/10" />
            <div className="absolute -right-2 -bottom-8 h-24 w-24 rounded-full bg-white/10" />
            <div className="relative flex items-center gap-4">
              <div className="flex-1">
                <p className="text-[11px] font-bold tracking-[0.12em] text-white/70 uppercase">
                  New here?
                </p>
                <p className="mt-1 text-[19px] leading-tight font-black">
                  R50 off your first move
                </p>
                <p className="mt-1 text-[12.5px] text-white/75">
                  Use code <span className="font-bold">MOVO50</span> at checkout
                </p>
              </div>
              <button
                onClick={() => showToast('MOVO50 applied — R50 off your first move 🎉')}
                className="press rounded-full bg-white px-4 py-2 text-[12.5px] font-bold text-brand-700"
              >
                Apply
              </button>
            </div>
          </div>

          {/* how it works */}
          <h2 className="mt-6 mb-2.5 text-[15px] font-bold tracking-tight">How MOVO works</h2>
          <div className="card-soft space-y-3 p-4">
            {[
              {
                n: 1,
                t: 'Tell us what to move',
                d: 'Pickup, drop-off, items and the size of load.',
              },
              {
                n: 2,
                t: 'Set your budget',
                d: 'Nearby drivers send their own price. Compare and pick.',
              },
              {
                n: 3,
                t: 'Track the load',
                d: 'Live ETA, condition photos, secure loading.',
              },
            ].map((s) => (
              <div key={s.n} className="flex gap-3">
                <span className="flex h-7 w-7 shrink-0 items-center justify-center rounded-full bg-brand-600 text-[12.5px] font-black text-white">
                  {s.n}
                </span>
                <div>
                  <p className="text-[13.5px] font-bold text-ink">{s.t}</p>
                  <p className="text-[12.5px] text-muted">{s.d}</p>
                </div>
              </div>
            ))}
          </div>

          {/* recent */}
          <h2 className="mt-6 mb-2.5 text-[15px] font-bold tracking-tight">Your recent moves</h2>
          <div className="space-y-2">
            {RECENT_ACTIVITY.map((a) => (
              <div key={a.id} className="card-soft flex items-center gap-3 p-3">
                <span className="flex h-10 w-10 items-center justify-center rounded-xl bg-slate-100 text-muted">
                  <History size={17} />
                </span>
                <div className="min-w-0 flex-1">
                  <p className="truncate text-[13.5px] font-bold text-ink">{a.title}</p>
                  <p className="truncate text-[12px] text-muted">{a.subtitle}</p>
                </div>
                <div className="text-right">
                  <p className="tnum text-[13.5px] font-bold text-ink">{fmtZAR(a.amount)}</p>
                  <p className="text-[11px] text-slate-400">{a.when}</p>
                </div>
              </div>
            ))}
          </div>

          <div className="h-6" />
        </div>
      </div>

      <BottomNav
        active="home"
        onChange={setCustTab}
        items={[
          { id: 'home', label: 'Home', icon: <HomeIcon size={19} /> },
          { id: 'activity', label: 'Activity', icon: <Clock size={19} /> },
          { id: 'messages', label: 'Messages', icon: <MessageCircle size={19} />, badge: 2 },
          { id: 'account', label: 'Account', icon: <User size={19} /> },
        ]}
      />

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

/* ---------------------------------------------------------------- Activity */

function PageHeader({ title, sub }: { title: string; sub?: string }) {
  return (
    <div className="px-5 pt-1 pb-3">
      <h1 className="text-[25px] leading-tight font-black tracking-tight">{title}</h1>
      {sub && <p className="mt-0.5 text-[13px] text-muted">{sub}</p>}
    </div>
  )
}

export function CustomerActivity() {
  const { setCustTab, setCustStep } = useStore()
  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto">
        <PageHeader title="Activity" sub="Every move you've booked" />
        <div className="space-y-2 px-5">
          {RECENT_ACTIVITY.map((a) => (
            <div key={a.id} className="card-soft p-3.5">
              <div className="flex items-start justify-between">
                <div>
                  <p className="text-[14px] font-bold text-ink">{a.title}</p>
                  <p className="text-[12.5px] text-muted">{a.subtitle}</p>
                </div>
                <p className="tnum text-[14px] font-bold">{fmtZAR(a.amount)}</p>
              </div>
              <div className="mt-2.5 flex items-center justify-between">
                <Badge tone="mint">{a.status}</Badge>
                <span className="text-[12px] text-slate-400">{a.when}</span>
              </div>
            </div>
          ))}
        </div>
        <div className="px-5 pt-5">
          <Button full variant="soft" onClick={() => setCustStep('request')} icon={<Plus size={16} />}>
            Book another move
          </Button>
        </div>
      </div>
      <BottomNav
        active="activity"
        onChange={setCustTab}
        items={[
          { id: 'home', label: 'Home', icon: <HomeIcon size={19} /> },
          { id: 'activity', label: 'Activity', icon: <Clock size={19} /> },
          { id: 'messages', label: 'Messages', icon: <MessageCircle size={19} />, badge: 2 },
          { id: 'account', label: 'Account', icon: <User size={19} /> },
        ]}
      />
    </div>
  )
}

/* ---------------------------------------------------------------- Messages */

export function CustomerMessages() {
  const { setCustTab, showToast } = useStore()
  const threads = [
    {
      name: 'Sipho N.',
      text: 'On my way, 6 minutes out. Ready the sofa?',
      time: '2m',
      unread: true,
    },
    { name: 'MOVO Support', text: 'Your receipt for move #4821 is ready.', time: '1d', unread: false },
    { name: 'Andile M.', text: 'Thanks for the tip, much appreciated 🙏', time: '2d', unread: false },
  ]
  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto">
        <PageHeader title="Messages" sub="Talk to your mover" />
        <div className="space-y-2 px-5">
          {threads.map((t) => (
            <button
              key={t.name}
              onClick={() => showToast(`Opening chat with ${t.name}`)}
              className="press card-soft flex w-full items-center gap-3 p-3 text-left"
            >
              <Avatar name={t.name} size={42} />
              <div className="min-w-0 flex-1">
                <p className="text-[14px] font-bold text-ink">{t.name}</p>
                <p className="truncate text-[12.5px] text-muted">{t.text}</p>
              </div>
              <div className="flex flex-col items-end gap-1">
                <span className="text-[11px] text-slate-400">{t.time}</span>
                {t.unread && <span className="h-2 w-2 rounded-full bg-brand-600" />}
              </div>
            </button>
          ))}
        </div>
      </div>
      <BottomNav
        active="messages"
        onChange={setCustTab}
        items={[
          { id: 'home', label: 'Home', icon: <HomeIcon size={19} /> },
          { id: 'activity', label: 'Activity', icon: <Clock size={19} /> },
          { id: 'messages', label: 'Messages', icon: <MessageCircle size={19} />, badge: 2 },
          { id: 'account', label: 'Account', icon: <User size={19} /> },
        ]}
      />
    </div>
  )
}

/* ----------------------------------------------------------------- Account */

export function CustomerAccount() {
  const { setCustTab, showToast } = useStore()
  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto">
        <PageHeader title="Account" />
        <div className="px-5">
          <div className="card flex items-center gap-3 p-4">
            <Avatar name="Thabo Nkosi" size={52} />
            <div className="flex-1">
              <p className="text-[15.5px] font-bold">Thabo Nkosi</p>
              <p className="text-[12.5px] text-muted">082 555 0198 · Glenwood, Durban</p>
              <div className="mt-1 flex items-center gap-1">
                <Stars value={5} size={13} />
                <span className="text-[12px] font-bold text-ink">5.0</span>
                <span className="text-[11.5px] text-muted">· 11 moves</span>
              </div>
            </div>
          </div>

          <div className="card-soft mt-3 divide-y divide-line">
            <Row label="Payment methods" value="Cash · Card" />
            <Row label="Saved addresses" value="3 places" />
            <Row label="MOVO Pass" value="Not active" />
            <Row label="Refer a friend" value="Earn R50" />
          </div>

          <div className="card-soft mt-3 divide-y divide-line">
            <button
              onClick={() => showToast('Safety centre opened')}
              className="press flex w-full items-center justify-between py-3 text-left"
            >
              <span className="flex items-center gap-2.5 text-[13.5px] font-semibold">
                <ShieldCheck size={17} className="text-brand-600" /> Safety centre
              </span>
              <ChevronRight size={16} className="text-slate-300" />
            </button>
            <button
              onClick={() => showToast('Support chat starting…')}
              className="press flex w-full items-center justify-between py-3 text-left"
            >
              <span className="flex items-center gap-2.5 text-[13.5px] font-semibold">
                <Headphones size={17} className="text-brand-600" /> Support
              </span>
              <ChevronRight size={16} className="text-slate-300" />
            </button>
            <button
              onClick={() => showToast('Coming soon')}
              className="press flex w-full items-center justify-between py-3 text-left"
            >
              <span className="flex items-center gap-2.5 text-[13.5px] font-semibold">
                <Wallet size={17} className="text-brand-600" /> Payment methods
              </span>
              <ChevronRight size={16} className="text-slate-300" />
            </button>
          </div>

          <div className="mt-4 flex items-center justify-center gap-1.5 text-[12px] text-slate-400">
            <Star size={12} className="fill-amber text-amber" />
            MOVO prototype v1.0 · Durban, ZA
          </div>
        </div>
      </div>
      <BottomNav
        active="account"
        onChange={setCustTab}
        items={[
          { id: 'home', label: 'Home', icon: <HomeIcon size={19} /> },
          { id: 'activity', label: 'Activity', icon: <Clock size={19} /> },
          { id: 'messages', label: 'Messages', icon: <MessageCircle size={19} />, badge: 2 },
          { id: 'account', label: 'Account', icon: <User size={19} /> },
        ]}
      />
    </div>
  )
}

MVOEOF
mkdir -p "src/screens"
cat > "src/screens/CustomerOffers.tsx" <<'MVOEOF'
import { useEffect, useMemo, useState } from 'react'
import {
  BadgeCheck,
  ChevronLeft,
  Clock,
  Phone,
  ShieldCheck,
  Star,
  Users,
  X,
} from 'lucide-react'
import { MapCanvas } from '../components/MapCanvas'
import {
  Avatar,
  Badge,
  Button,
  Chip,
  Sheet,
  Stars,
  cn,
} from '../components/UI'
import { MOCK_DRIVERS } from '../lib/data'
import { estimate, fmtZAR } from '../lib/geo'
import { useStore } from '../store'
import type { Quote } from '../lib/types'

type Sort = 'recommended' | 'cheapest' | 'fastest'

export function CustomerOffers() {
  const { request, quotes, addQuote, setCustStep, showToast, acceptQuote, live } =
    useStore()
  const [sort, setSort] = useState<Sort>('recommended')
  const [expanding, setExpanding] = useState(false)
  const [confirming, setConfirming] = useState<Quote | null>(null)
  const [profiling, setProfiling] = useState<Quote | null>(null)

  const est = estimate(request)

  // simulate drivers quoting against the customer's budget
  useEffect(() => {
    if (live) return // real quotes arrive over Supabase Realtime
    if (quotes.length > 0) return
    const spread = [0.92, 1.04, 0.97, 1.12, 0.88]
    const timeouts = MOCK_DRIVERS.slice(0, 3).map((d, i) =>
      setTimeout(
        () => {
          const price = Math.max(
            Math.round((est.total * spread[i]) / 10) * 10,
            Math.round(request.budget * 0.8),
          )
          addQuote({
            id: d.id,
            driverId: d.id,
            name: d.name,
            rating: d.rating,
            trips: d.trips,
            vehicle: d.vehicle,
            plate: d.plate,
            price,
            etaMin: 3 + i * 4,
            badge: d.badge,
            verified: d.verified,
            helpers: i === 0 ? 1 : 0,
          })
        },
        1400 + i * 2600,
      ),
    )
    const expand = setTimeout(() => setExpanding(true), 8000)
    return () => {
      timeouts.forEach(clearTimeout)
      clearTimeout(expand)
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  const sorted = useMemo(() => {
    const list = [...quotes]
    if (sort === 'cheapest') list.sort((a, b) => a.price - b.price)
    else if (sort === 'fastest') list.sort((a, b) => a.etaMin - b.etaMin)
    else list.sort((a, b) => b.rating * 100 + b.trips / 1000 - (a.rating * 100 + a.trips / 1000))
    return list
  }, [quotes, sort])

  const cheapest = quotes.length ? Math.min(...quotes.map((q) => q.price)) : 0
  const fastest = quotes.length ? Math.min(...quotes.map((q) => q.etaMin)) : 0
  const topRated = quotes.length ? Math.max(...quotes.map((q) => q.rating)) : 0

  const confirmBooking = () => {
    if (!confirming) return
    void acceptQuote(confirming)
    setConfirming(null)
  }

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      {/* map */}
      <div className="relative h-[190px] shrink-0 overflow-hidden bg-brand-50">
        <MapCanvas
          className="h-full w-full"
          pickup={request.pickup}
          dropoff={request.dropoff}
          dimmed
        />
        <div className="absolute inset-x-0 top-0 flex items-start justify-between p-3">
          <button
            onClick={() => setCustStep('request')}
            className="press flex h-9 w-9 items-center justify-center rounded-full bg-white text-ink shadow-md"
          >
            <ChevronLeft size={19} />
          </button>
          <button
            onClick={() => {
              setCustStep('home')
              showToast('Request cancelled')
            }}
            className="press flex h-9 w-9 items-center justify-center rounded-full bg-white text-ink shadow-md"
          >
            <X size={18} />
          </button>
        </div>
        <div className="absolute inset-x-0 bottom-0 flex justify-center pb-3">
          <div className="animate-pulse flex items-center gap-2 rounded-full bg-ink/90 px-3.5 py-2 text-[12px] font-bold text-white shadow-lg backdrop-blur">
            <span className="h-2 w-2 animate-ping rounded-full bg-brand-300" />
            {quotes.length === 0
              ? expanding
                ? 'Widening search to 15 km…'
                : 'Finding movers near you…'
              : `${quotes.length} mover${quotes.length > 1 ? 's' : ''} available`}
          </div>
        </div>
      </div>

      <div className="min-h-0 flex-1 overflow-y-auto">
        {/* header */}
        <div className="px-5 pt-4">
          <h1 className="text-[21px] leading-tight font-black tracking-tight">
            {quotes.length === 0 ? 'Getting your quotes' : 'Compare and choose'}
          </h1>
          <p className="mt-1 text-[13px] text-muted">
            {request.pickup.label} → {request.dropoff.label} · {est.distanceKm.toFixed(1)} km
          </p>
          <div className="mt-3 flex items-center gap-2 rounded-2xl bg-brand-50 px-3.5 py-2.5">
            <ShieldCheck size={16} className="shrink-0 text-brand-600" />
            <p className="text-[12.5px] font-semibold text-brand-800">
              Your budget: <span className="font-black">{fmtZAR(request.budget)}</span> ·{' '}
              {quotes.length
                ? `${quotes.filter((q) => q.price <= request.budget).length} within budget`
                : 'drivers will bid against it'}
            </p>
          </div>
        </div>

        {/* sort */}
        <div className="scroll-x no-scrollbar mt-3 px-5">
          <Chip active={sort === 'recommended'} onClick={() => setSort('recommended')}>
            Recommended
          </Chip>
          <Chip active={sort === 'cheapest'} onClick={() => setSort('cheapest')}>
            Cheapest
          </Chip>
          <Chip active={sort === 'fastest'} onClick={() => setSort('fastest')}>
            Fastest
          </Chip>
        </div>

        {/* quotes */}
        <div className="space-y-2.5 px-5 pt-3">
          {quotes.length === 0 &&
            [0, 1].map((i) => (
              <div key={i} className="shimmer rounded-2xl border border-line bg-white p-3.5">
                <div className="flex items-center gap-3">
                  <div className="h-11 w-11 rounded-full bg-slate-100" />
                  <div className="flex-1 space-y-2">
                    <div className="h-3 w-32 rounded-full bg-slate-100" />
                    <div className="h-2.5 w-24 rounded-full bg-slate-100" />
                  </div>
                  <div className="h-5 w-14 rounded-full bg-slate-100" />
                </div>
              </div>
            ))}

          {sorted.map((q) => {
            const over = q.price > request.budget
            const tags = [
              q.price === cheapest && 'Cheapest',
              q.etaMin === fastest && 'Fastest',
              q.rating === topRated && 'Top rated',
            ].filter(Boolean) as string[]
            return (
              <div
                key={q.id}
                className="animate-pop-in card p-3.5"
              >
                <div className="flex items-start gap-3">
                  <Avatar name={q.name} size={46} online />
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center gap-1.5">
                      <p className="truncate text-[14.5px] font-bold text-ink">{q.name}</p>
                      {q.verified && (
                        <BadgeCheck size={15} className="shrink-0 text-brand-600" strokeWidth={2.6} />
                      )}
                    </div>
                    <div className="mt-0.5 flex items-center gap-1.5 text-[12px] text-muted">
                      <span className="flex items-center gap-0.5 font-bold text-ink">
                        <Star size={12} className="fill-amber text-amber" />
                        {q.rating.toFixed(2)}
                      </span>
                      <span>·</span>
                      <span>{q.trips.toLocaleString()} moves</span>
                      {q.helpers ? (
                        <>
                          <span>·</span>
                          <span className="flex items-center gap-0.5 font-semibold text-brand-700">
                            <Users size={11} /> +{q.helpers} helper
                          </span>
                        </>
                      ) : null}
                    </div>
                    <div className="mt-1.5 flex flex-wrap gap-1.5">
                      <Badge tone="neutral">{q.vehicle}</Badge>
                      {q.badge && <Badge tone="mint">{q.badge}</Badge>}
                      {tags.map((t) => (
                        <Badge key={t} tone="brand">
                          {t}
                        </Badge>
                      ))}
                    </div>
                  </div>
                  <div className="shrink-0 text-right">
                    <p className={cn('text-[19px] leading-none font-black', over ? 'text-coral' : 'text-ink')}>
                      {fmtZAR(q.price)}
                    </p>
                    <p className="mt-1 flex items-center justify-end gap-1 text-[11.5px] font-semibold text-muted">
                      <Clock size={11} /> {q.etaMin} min away
                    </p>
                    {over && (
                      <p className="text-[10.5px] font-bold text-coral">
                        +{fmtZAR(q.price - request.budget)} over
                      </p>
                    )}
                  </div>
                </div>

                {q.note && (
                  <p className="mt-2.5 rounded-xl bg-slate-50 px-3 py-2 text-[12px] text-muted">
                    “{q.note}”
                  </p>
                )}

                <div className="mt-3 flex gap-2">
                  <Button
                    variant="outline"
                    size="sm"
                    full
                    onClick={() => setProfiling(q)}
                  >
                    Profile
                  </Button>
                  <Button
                    variant="soft"
                    size="sm"
                    onClick={() => showToast(`Calling ${q.name}…`)}
                    icon={<Phone size={13} />}
                  >
                    Call
                  </Button>
                  <Button size="sm" full onClick={() => setConfirming(q)}>
                    Select
                  </Button>
                </div>
              </div>
            )
          })}

          <div className="h-4" />
        </div>
      </div>

      {/* driver profile sheet */}
      <Sheet open={!!profiling} onClose={() => setProfiling(null)} title="Mover profile">
        {profiling && (
          <div>
            <div className="flex items-center gap-3">
              <Avatar name={profiling.name} size={58} online />
              <div className="min-w-0 flex-1">
                <p className="text-[17px] font-bold">{profiling.name}</p>
                <div className="mt-0.5 flex items-center gap-1.5 text-[12.5px] text-muted">
                  <Stars value={profiling.rating} size={13} />
                  <span className="font-bold text-ink">{profiling.rating.toFixed(2)}</span>
                  <span>· {profiling.trips.toLocaleString()} moves</span>
                </div>
              </div>
            </div>

            <div className="mt-4 grid grid-cols-3 gap-2">
              {[
                ['On-time', '98%'],
                ['Damage-free', '99.4%'],
                ['Response', '~2 min'],
              ].map(([k, v]) => (
                <div key={k} className="rounded-xl bg-brand-50/70 p-2.5 text-center">
                  <p className="tnum text-[15px] font-black text-brand-700">{v}</p>
                  <p className="text-[10.5px] font-semibold text-muted">{k}</p>
                </div>
              ))}
            </div>

            <div className="card-soft mt-3 divide-y divide-line">
              <div className="flex items-center justify-between py-2.5 px-3.5">
                <span className="text-[13px] text-muted">Vehicle</span>
                <span className="text-[13px] font-bold">{profiling.vehicle}</span>
              </div>
              <div className="flex items-center justify-between py-2.5 px-3.5">
                <span className="text-[13px] text-muted">Registration</span>
                <span className="text-[13px] font-bold">{profiling.plate}</span>
              </div>
              <div className="flex items-center justify-between py-2.5 px-3.5">
                <span className="text-[13px] text-muted">ID &amp; background check</span>
                <Badge tone="mint">Verified</Badge>
              </div>
              <div className="flex items-center justify-between py-2.5 px-3.5">
                <span className="text-[13px] text-muted">Cargo insurance</span>
                <Badge tone="mint">Covered</Badge>
              </div>
            </div>

            <p className="mt-4 mb-2 text-[13px] font-bold">Recent reviews</p>
            <div className="space-y-2">
              {[
                ['Nadia K.', 'Moved a 3-seater and fridge, wrapped everything. Arrived early.'],
                ['Deepak P.', 'Careful with the stairs, helped carry up. Great communication.'],
                ['Lerato M.', 'Rubble job, clean and fast. Recommended.'],
              ].map(([who, text]) => (
                <div key={who} className="card-soft p-3">
                  <div className="flex items-center gap-2">
                    <Stars value={5} size={11} />
                    <span className="text-[12px] font-bold">{who}</span>
                  </div>
                  <p className="mt-1 text-[12.5px] text-muted">“{text}”</p>
                </div>
              ))}
            </div>

            <Button full size="lg" className="mt-4" onClick={() => setConfirming(profiling)}>
              Choose {profiling.name.split(' ')[0]} · {fmtZAR(profiling.price)}
            </Button>
          </div>
        )}
      </Sheet>

      {/* confirm sheet */}
      <Sheet open={!!confirming} onClose={() => setConfirming(null)} title="Confirm your mover">
        {confirming && (
          <div>
            <div className="flex items-center gap-3">
              <Avatar name={confirming.name} size={50} online />
              <div>
                <p className="text-[16px] font-bold">{confirming.name}</p>
                <div className="flex items-center gap-1.5 text-[12px] text-muted">
                  <Stars value={confirming.rating} size={12} />
                  <span className="font-bold text-ink">{confirming.rating.toFixed(2)}</span>
                  <span>· {confirming.trips.toLocaleString()} moves</span>
                </div>
              </div>
            </div>

            <div className="card-soft mt-4 divide-y divide-line">
              <div className="flex justify-between py-2.5 text-[13px]">
                <span className="text-muted">Move price</span>
                <span className="font-semibold">{fmtZAR(confirming.price)}</span>
              </div>
              <div className="flex justify-between py-2.5 text-[13px]">
                <span className="text-muted">Service fee</span>
                <span className="font-semibold">Included</span>
              </div>
              <div className="flex justify-between py-2.5 text-[13px]">
                <span className="text-muted">Payment</span>
                <span className="font-semibold capitalize">{request.payment}</span>
              </div>
              <div className="flex justify-between py-3 text-[15px]">
                <span className="font-bold">Total</span>
                <span className="font-black text-brand-700">{fmtZAR(confirming.price)}</span>
              </div>
            </div>

            <Button full size="lg" className="mt-4" onClick={confirmBooking}>
              Book {confirming.name.split(' ')[0]} · {fmtZAR(confirming.price)}
            </Button>
            <p className="mt-2 text-center text-[11.5px] text-muted">
              Free cancellation for 2 minutes after booking
            </p>
          </div>
        )}
      </Sheet>
    </div>
  )
}

MVOEOF
mkdir -p "src/screens"
cat > "src/screens/CustomerRequest.tsx" <<'MVOEOF'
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

MVOEOF
mkdir -p "src/screens"
cat > "src/screens/CustomerTracking.tsx" <<'MVOEOF'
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


MVOEOF
mkdir -p "src/screens"
cat > "src/screens/DriverApp.tsx" <<'MVOEOF'
import { useEffect, useMemo } from 'react'
import { PLACES } from '../lib/data'
import { estimate, itemSummary } from '../lib/geo'
import { useStore } from '../store'
import { DriverBid } from './DriverBid'
import { DriverHome } from './DriverHome'
import { DriverJob } from './DriverJob'
import { DriverWaiting } from './DriverWaiting'
import type { BidRequest, Place } from '../lib/types'

export const PLACE_BY_LABEL: Record<string, Place> = {
  Glenwood: PLACES[0],
  Westville: PLACES[1],
  Umhlanga: PLACES[2],
  Berea: PLACES[3],
  Chatsworth: PLACES[4],
  Pinetown: PLACES[5],
  Umgeni: PLACES[6],
  Phoenix: PLACES[7],
  Ballito: PLACES[8],
  Amanzimtoti: PLACES[9],
  Kloof: PLACES[10],
  Verulam: PLACES[11],
}

export function DriverApp() {
  const {
    request,
    custStep,
    selected,
    stage,
    driverMode,
    driverRequest,
    openJobs,
    live,
    setDriverMode,
    setDriverRequest,
    resetTrip,
    showToast,
  } = useStore()

  const liveRequest: BidRequest | null = useMemo(() => {
    if (live) return openJobs[0] ?? null
    if (custStep !== 'offers' && custStep !== 'tracking') return null
    const est = estimate(request)
    return {
      id: 'live',
      from: request.pickup,
      to: request.dropoff,
      items: itemSummary(request),
      distance: est.distanceKm,
      budget: request.budget,
      size: est.units > 8 ? 'Heavy' : est.units > 3 ? 'Medium' : 'Small',
      posted: 'just now',
      customer: 'Thabo Nkosi',
      customerRating: 5.0,
    }
  }, [custStep, request, live, openJobs])

  // customer picked our bid -> we get the job
  useEffect(() => {
    if (selected?.isYou && stage !== 'complete') {
      setDriverMode('job')
      if (!driverRequest && liveRequest) setDriverRequest(liveRequest)
    }
    // customer picked someone else -> our pending bid is dead
    if (selected && !selected.isYou && driverMode === 'waiting') {
      setDriverMode('home')
      showToast('Another mover was chosen for that job')
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [selected, stage])

  const openBid = (r: BidRequest) => {
    setDriverRequest(r)
    setDriverMode('bid')
  }

  const cancelBid = () => {
    setDriverMode('home')
    setDriverRequest(null)
    resetTrip()
  }

  if (driverMode === 'bid' && driverRequest) {
    return (
      <DriverBid
        request={driverRequest}
        onBack={() => setDriverMode('home')}
        onSend={() => setDriverMode('waiting')}
      />
    )
  }

  if (driverMode === 'waiting' && driverRequest) {
    return (
      <DriverWaiting
        request={driverRequest}
        onCancel={cancelBid}
        onAccepted={() => setDriverMode('job')}
      />
    )
  }

  if (driverMode === 'job') {
    return (
      <DriverJob
        request={driverRequest ?? liveRequest}
        onExit={() => {
          setDriverMode('home')
          setDriverRequest(null)
        }}
      />
    )
  }

  return <DriverHome liveRequest={liveRequest} onOpenBid={openBid} />
}

MVOEOF
mkdir -p "src/screens"
cat > "src/screens/DriverBid.tsx" <<'MVOEOF'
import { useState } from 'react'
import {
  ChevronLeft,
  Clock,
  Info,
  MapPin,
  Star,
  TrendingUp,
  Truck,
  User,
} from 'lucide-react'
import { MapCanvas } from '../components/MapCanvas'
import { Badge, Button, cn } from '../components/UI'
import { fmtZAR } from '../lib/geo'
import { useStore } from '../store'
import type { BidRequest } from '../lib/types'

export function DriverBid({
  request,
  onBack,
  onSend,
}: {
  request: BidRequest
  onBack: () => void
  onSend: (price: number) => void
}) {
  const { driver, addQuote, setBidPrice, setBidSent, showToast, sendBid } = useStore()
  const [price, setPrice] = useState(Math.round(request.budget / 10) * 10)
  const [helpers, setHelpers] = useState(false)
  const [note, setNote] = useState('')

  const marketLow = Math.round((request.budget * 0.85) / 10) * 10
  const marketHigh = Math.round((request.budget * 1.12) / 10) * 10
  const total = price + (helpers ? 120 : 0)

  const quick = [
    { label: 'Market low', value: marketLow },
    { label: 'Match budget', value: Math.round(request.budget / 10) * 10 },
    { label: 'Competitive', value: Math.round((request.budget * 0.95) / 10) * 10 },
    { label: 'Premium', value: Math.round((request.budget * 1.1) / 10) * 10 },
  ]

  const send = () => {
    setBidPrice(total)
    setBidSent(true)
    addQuote({
      id: 'me',
      driverId: 'me',
      name: driver.name,
      rating: driver.rating,
      trips: driver.trips,
      vehicle: driver.vehicle,
      plate: driver.plate,
      price: total,
      etaMin: 4,
      badge: 'Your bid',
      verified: true,
      helpers: helpers ? 1 : 0,
      note: note || undefined,
      isYou: true,
    })
    void sendBid(total, note || undefined, helpers ? 1 : 0, request.id)
    onSend(total)
    showToast('Price sent to the customer')
  }

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="flex items-center gap-3 px-4 pt-1 pb-3">
        <button
          onClick={onBack}
          className="press flex h-9 w-9 items-center justify-center rounded-full bg-slate-100 text-ink"
        >
          <ChevronLeft size={19} />
        </button>
        <h1 className="text-[18px] font-black tracking-tight">Send your price</h1>
      </div>

      <div className="min-h-0 flex-1 overflow-y-auto">
        {/* map */}
        <div className="relative h-[150px] overflow-hidden bg-brand-50">
          <MapCanvas className="h-full w-full" pickup={request.from} dropoff={request.to} />
          <div className="absolute top-3 left-3 rounded-full bg-white/95 px-3 py-1.5 text-[11.5px] font-bold shadow-md backdrop-blur">
            {request.distance.toFixed(1)} km · {request.size} load
          </div>
        </div>

        <div className="px-5">
          {/* route */}
          <div className="card-soft mt-4 p-3.5">
            <div className="flex items-center gap-3">
              <span className="flex h-8 w-8 items-center justify-center rounded-full bg-brand-50 text-brand-600">
                <MapPin size={15} />
              </span>
              <div className="min-w-0 flex-1">
                <p className="truncate text-[13.5px] font-bold">{request.from.address}</p>
                <p className="text-[11.5px] text-muted">Pickup</p>
              </div>
            </div>
            <div className="ml-4 h-4 border-l-2 border-dashed border-line" />
            <div className="flex items-center gap-3">
              <span className="flex h-8 w-8 items-center justify-center rounded-full bg-ink text-white">
                <MapPin size={15} />
              </span>
              <div className="min-w-0 flex-1">
                <p className="truncate text-[13.5px] font-bold">{request.to.address}</p>
                <p className="text-[11.5px] text-muted">Drop-off</p>
              </div>
            </div>
          </div>

          {/* customer + items */}
          <div className="mt-3 flex items-center gap-3">
            <span className="flex h-10 w-10 items-center justify-center rounded-full bg-brand-50 text-brand-600">
              <User size={17} />
            </span>
            <div className="flex-1">
              <p className="text-[13.5px] font-bold">{request.customer}</p>
              <p className="flex items-center gap-1 text-[11.5px] text-muted">
                <Star size={11} className="fill-amber text-amber" />
                {request.customerRating.toFixed(1)} · {request.posted}
              </p>
            </div>
            <div className="flex flex-wrap justify-end gap-1">
              {request.items.map((i) => (
                <Badge key={i} tone="neutral">
                  {i}
                </Badge>
              ))}
            </div>
          </div>

          {/* market */}
          <div className="card mt-4 border border-brand-100 bg-brand-50/60 p-3.5">
            <div className="flex items-center gap-2">
              <TrendingUp size={15} className="text-brand-600" />
              <p className="text-[12.5px] font-bold text-brand-800">Market rate for this trip</p>
            </div>
            <p className="mt-1.5 text-[13px] font-black text-brand-700">
              {fmtZAR(marketLow)} – {fmtZAR(marketHigh)}
            </p>
            <p className="mt-0.5 text-[11.5px] text-brand-700/70">
              Customer's budget: {fmtZAR(request.budget)} · 14 similar jobs today
            </p>
          </div>

          {/* price */}
          <div className="mt-4">
            <p className="mb-2 text-[13.5px] font-bold">Your price</p>
            <div className="relative">
              <span className="absolute top-1/2 left-4 -translate-y-1/2 text-[17px] font-bold text-muted">
                R
              </span>
              <input
                type="number"
                value={price}
                onChange={(e) => setPrice(Math.max(0, Number(e.target.value)))}
                className="input-field tnum !py-3.5 !pl-8 !text-[22px] !font-black"
              />
            </div>
            <div className="mt-2 flex flex-wrap gap-2">
              {quick.map((q) => (
                <button
                  key={q.label}
                  onClick={() => setPrice(q.value)}
                  className={cn(
                    'press rounded-full border px-3 py-1.5 text-[12px] font-bold',
                    price === q.value
                      ? 'border-brand-600 bg-brand-600 text-white'
                      : 'border-line bg-white text-ink-2',
                  )}
                >
                  {q.label} · {fmtZAR(q.value)}
                </button>
              ))}
            </div>
          </div>

          {/* helpers */}
          <button
            onClick={() => setHelpers(!helpers)}
            className={cn(
              'press mt-4 flex w-full items-center gap-3 rounded-2xl border p-3.5 text-left',
              helpers ? 'border-brand-500 bg-brand-50/70' : 'border-line bg-white',
            )}
          >
            <span
              className={cn(
                'flex h-9 w-9 items-center justify-center rounded-xl',
                helpers ? 'bg-brand-600 text-white' : 'bg-slate-100 text-muted',
              )}
            >
              <User size={17} />
            </span>
            <span className="flex-1">
              <span className="block text-[13.5px] font-bold">Bring a helper</span>
              <span className="block text-[11.5px] text-muted">
                Great for heavy items — +R120
              </span>
            </span>
            <span
              className={cn(
                'relative h-6 w-11 rounded-full transition-colors',
                helpers ? 'bg-brand-600' : 'bg-slate-200',
              )}
            >
              <span
                className={cn(
                  'absolute top-0.5 h-5 w-5 rounded-full bg-white shadow transition-all',
                  helpers ? 'left-[22px]' : 'left-0.5',
                )}
              />
            </span>
          </button>

          {/* note */}
          <textarea
            value={note}
            onChange={(e) => setNote(e.target.value)}
            rows={2}
            placeholder="Message to the customer (optional)"
            className="input-field mt-3 resize-none"
          />

          <div className="mt-4 flex items-start gap-2 rounded-xl bg-slate-50 p-3 text-[11.5px] text-muted">
            <Info size={14} className="mt-0.5 shrink-0" />
            <span>
              MOVO takes 12% of the trip price. Fuel is included in your rate. Tips are 100% yours.
            </span>
          </div>

          <div className="h-4" />
        </div>
      </div>

      <div className="safe-b shrink-0 border-t border-line bg-white px-5 pt-3 pb-3">
        <Button full size="lg" onClick={send} icon={<Truck size={16} />}>
          Send price of {fmtZAR(total)}
        </Button>
        <p className="mt-1.5 flex items-center justify-center gap-1 text-[11px] text-muted">
          <Clock size={11} /> The customer usually replies in under 2 minutes
        </p>
      </div>
    </div>
  )
}

MVOEOF
mkdir -p "src/screens"
cat > "src/screens/DriverHome.tsx" <<'MVOEOF'
import { useEffect, useState } from 'react'
import {
  ArrowRight,
  Bell,
  ChevronRight,
  Clock,
  MapPin,
  Star,
  TrendingUp,
  Truck,
  Wallet,
  Zap,
} from 'lucide-react'
import { BottomNav } from '../components/BottomNav'
import { Avatar, Badge, Button, Chip, cn } from '../components/UI'
import { DRIVER_EARNINGS_WEEK, NEARBY_REQUESTS } from '../lib/data'
import { fmtZAR } from '../lib/geo'
import { useStore } from '../store'
import { useAuth } from '../hooks/useAuth'
import { PLACE_BY_LABEL } from './DriverApp'
import type { BidRequest } from '../lib/types'

export function DriverHome({
  liveRequest,
  onOpenBid,
}: {
  liveRequest: BidRequest | null
  onOpenBid: (r: BidRequest) => void
}) {
  const { driver, setDriver, driverTab, setDriverTab, showToast, live } = useStore()
  const { setOnline } = useAuth()
  const [countdown, setCountdown] = useState(30)

  useEffect(() => {
    if (!liveRequest) return
    setCountdown(30)
    const t = setInterval(() => setCountdown((c) => (c > 0 ? c - 1 : 0)), 1000)
    return () => clearInterval(t)
  }, [liveRequest])

  const mockRequests: BidRequest[] = NEARBY_REQUESTS.map((r) => ({
    id: r.id,
    from: PLACE_BY_LABEL[r.from] ?? PLACE_BY_LABEL['Glenwood'],
    to: PLACE_BY_LABEL[r.to] ?? PLACE_BY_LABEL['Westville'],
    items: r.items,
    distance: r.distance,
    budget: r.budget,
    size: r.size,
    posted: r.posted,
    customer: 'MOVO customer',
    customerRating: 4.7 + Math.random() * 0.3,
  }))

  if (driverTab === 'earnings') return <DriverEarnings />
  if (driverTab === 'profile') return <DriverProfile />

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto">
        {/* header */}
        <div className="flex items-center justify-between px-5 pt-1 pb-3">
          <div className="flex items-center gap-3">
            <Avatar name={driver.name} size={44} online={driver.online} />
            <div>
              <p className="text-[15.5px] leading-tight font-bold">{driver.name}</p>
              <p className="text-[11.5px] text-muted">
                {driver.vehicle} · {driver.plate}
              </p>
            </div>
          </div>
          <button
            onClick={() => showToast('No new alerts')}
            className="press relative flex h-9 w-9 items-center justify-center rounded-full bg-slate-100 text-ink"
          >
            <Bell size={16} />
            {liveRequest && (
              <span className="absolute top-1.5 right-2 h-2 w-2 rounded-full bg-coral" />
            )}
          </button>
        </div>

        {/* online toggle */}
        <div className="px-5">
          <div
            className={cn(
              'flex items-center gap-3 rounded-2xl p-3.5 transition-colors',
              driver.online ? 'bg-ink text-white' : 'bg-slate-100 text-ink',
            )}
          >
            <span
              className={cn(
                'flex h-10 w-10 items-center justify-center rounded-xl',
                driver.online ? 'bg-brand-600 text-white' : 'bg-white text-muted',
              )}
            >
              <Truck size={19} />
            </span>
            <div className="flex-1">
              <p className="text-[14px] font-bold">{driver.online ? 'You are online' : 'You are offline'}</p>
              <p className="text-[11.5px] opacity-70">
                {driver.online ? 'Accepting jobs around you' : 'Go online to start earning'}
              </p>
            </div>
            <button
              onClick={() => {
                const next = !driver.online
                setDriver({ online: next })
                if (live) void setOnline(next)
                showToast(next ? 'You are online — go get that R' : 'You are offline')
              }}
              className={cn(
                'relative h-8 w-14 rounded-full transition-colors',
                driver.online ? 'bg-brand-500' : 'bg-slate-300',
              )}
            >
              <span
                className={cn(
                  'absolute top-1 h-6 w-6 rounded-full bg-white shadow transition-all',
                  driver.online ? 'left-7' : 'left-1',
                )}
              />
            </button>
          </div>
        </div>

        {/* earnings */}
        <div className="px-5">
          <div className="card mt-3 overflow-hidden p-4">
            <div className="flex items-start justify-between">
              <div>
                <p className="text-[11px] font-bold tracking-[0.12em] text-muted uppercase">
                  Today's earnings
                </p>
                <p className="tnum mt-0.5 text-[28px] leading-none font-black text-ink">
                  {fmtZAR(driver.earningsToday)}
                </p>
                <p className="mt-1 flex items-center gap-1 text-[11.5px] font-bold text-[#07836f]">
                  <TrendingUp size={12} /> +18% vs last Tuesday
                </p>
              </div>
              <div className="text-right">
                <p className="flex items-center gap-1 text-[13px] font-bold">
                  <Star size={13} className="fill-amber text-amber" />
                  {driver.rating}
                </p>
                <p className="text-[11px] text-muted">{driver.trips.toLocaleString()} moves</p>
              </div>
            </div>
            <div className="mt-3 flex h-[70px] items-stretch gap-1.5">
              {DRIVER_EARNINGS_WEEK.map((d, i) => {
                const max = Math.max(...DRIVER_EARNINGS_WEEK.map((x) => x.amount))
                const h = (d.amount / max) * 100
                const today = i === DRIVER_EARNINGS_WEEK.length - 1
                return (
                  <div key={d.day} className="flex flex-1 flex-col items-center gap-1">
                    <div className="flex w-full flex-1 items-end">
                      <div
                        className={cn(
                          'w-full rounded-t-md',
                          today ? 'bg-brand-600' : 'bg-brand-200',
                        )}
                        style={{ height: `${h}%` }}
                      />
                    </div>
                    <span
                      className={cn(
                        'text-[9.5px] font-bold',
                        today ? 'text-brand-700' : 'text-slate-400',
                      )}
                    >
                      {d.day}
                    </span>
                  </div>
                )
              })}
            </div>
          </div>
        </div>

        {/* live request */}
        {liveRequest && (
          <div className="px-5 pt-4">
            <div className="relative overflow-hidden rounded-2xl bg-gradient-to-br from-brand-700 to-brand-500 p-4 text-white shadow-[0_16px_34px_-20px_rgba(11,95,214,1)]">
              <div className="absolute -top-8 -right-4 h-24 w-24 rounded-full bg-white/10" />
              <div className="relative">
                <div className="flex items-center justify-between">
                  <span className="flex items-center gap-1.5 rounded-full bg-white/20 px-2.5 py-1 text-[10.5px] font-black tracking-[0.1em] uppercase">
                    <Zap size={11} className="fill-amber text-amber" /> New request
                  </span>
                  <span className="tnum flex items-center gap-1 text-[12px] font-bold">
                    <Clock size={12} /> 0:{String(countdown).padStart(2, '0')}
                  </span>
                </div>
                <p className="mt-2.5 text-[17px] leading-tight font-black">
                  {liveRequest.from.label} → {liveRequest.to.label}
                </p>
                <p className="mt-1 text-[12.5px] text-white/80">
                  {liveRequest.distance.toFixed(1)} km · {liveRequest.size} load ·{' '}
                  {liveRequest.items.join(', ')}
                </p>
                <div className="mt-3 flex items-center gap-2">
                  <span className="rounded-xl bg-white/15 px-3 py-2 text-[13px] font-bold">
                    Budget {fmtZAR(liveRequest.budget)}
                  </span>
                  <Button
                    size="sm"
                    className="ml-auto !bg-none !bg-white !text-brand-700 !shadow-none"
                    onClick={() => onOpenBid(liveRequest)}
                    icon={<ArrowRight size={14} />}
                  >
                    Send price
                  </Button>
                </div>
              </div>
            </div>
          </div>
        )}

        {/* nearby */}
        <div className="px-5 pt-5">
          <div className="mb-2 flex items-center justify-between">
            <h2 className="text-[15px] font-bold tracking-tight">Requests near you</h2>
            <Chip icon={<MapPin size={12} />}>15 km radius</Chip>
          </div>
          <div className="space-y-2">
            {mockRequests.map((r) => (
              <button
                key={r.id}
                onClick={() => onOpenBid(r)}
                className="press card-soft flex w-full items-center gap-3 p-3 text-left"
              >
                <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl bg-brand-50 text-brand-600">
                  <Truck size={19} />
                </span>
                <div className="min-w-0 flex-1">
                  <p className="truncate text-[13.5px] font-bold">
                    {r.from.label} → {r.to.label}
                  </p>
                  <p className="truncate text-[11.5px] text-muted">
                    {r.distance.toFixed(1)} km · {r.items.join(', ')}
                  </p>
                  <div className="mt-1 flex items-center gap-1.5">
                    <Badge tone="neutral">{r.size}</Badge>
                    <span className="text-[10.5px] text-slate-400">{r.posted}</span>
                  </div>
                </div>
                <div className="shrink-0 text-right">
                  <p className="text-[13px] font-black text-brand-700">~{fmtZAR(r.budget)}</p>
                  <ChevronRight size={15} className="mt-1 ml-auto text-slate-300" />
                </div>
              </button>
            ))}
          </div>

          <div className="card-soft mt-4 flex items-center gap-3 p-3.5">
            <span className="flex h-10 w-10 items-center justify-center rounded-xl bg-mint/15 text-[#07836f]">
              <Wallet size={18} />
            </span>
            <div className="flex-1">
              <p className="text-[13px] font-bold">Payouts every Friday</p>
              <p className="text-[11.5px] text-muted">FNB •••• 4471 · instant payout available</p>
            </div>
            <ChevronRight size={16} className="text-slate-300" />
          </div>

          <div className="h-5" />
        </div>
      </div>

      <BottomNav
        active="home"
        onChange={setDriverTab}
        items={[
          { id: 'home', label: 'Requests', icon: <Truck size={19} />, badge: liveRequest ? 1 : 0 },
          { id: 'earnings', label: 'Earnings', icon: <Wallet size={19} /> },
          { id: 'profile', label: 'Profile', icon: <Avatar name={driver.name} size={19} /> },
        ]}
      />
    </div>
  )
}

/* --------------------------------------------------------------- Earnings */

function DriverEarnings() {
  const { driver, setDriverTab, showToast } = useStore()
  const max = Math.max(...DRIVER_EARNINGS_WEEK.map((d) => d.amount))
  const week = DRIVER_EARNINGS_WEEK.reduce((s, d) => s + d.amount, 0)

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto px-5">
        <h1 className="pt-1 pb-3 text-[25px] leading-tight font-black tracking-tight">Earnings</h1>

        <div className="card overflow-hidden">
          <div className="bg-gradient-to-br from-brand-700 to-brand-500 p-5 text-white">
            <p className="text-[11px] font-bold tracking-[0.12em] text-white/70 uppercase">
              This week
            </p>
            <p className="tnum mt-1 text-[34px] leading-none font-black">{fmtZAR(week)}</p>
            <p className="mt-2 flex items-center gap-1 text-[12px] font-bold text-mint">
              <TrendingUp size={13} /> 14% more than last week
            </p>
          </div>
          <div className="flex items-center justify-between p-4">
            <div>
              <p className="text-[11.5px] text-muted">Available now</p>
              <p className="tnum text-[20px] font-black">{fmtZAR(driver.earningsToday)}</p>
            </div>
            <Button size="sm" onClick={() => showToast('Instant payout on its way!')}>
              Cash out
            </Button>
          </div>
        </div>

        <h2 className="mt-5 mb-2 text-[15px] font-bold tracking-tight">Last 7 days</h2>
        <div className="card-soft p-4">
          {DRIVER_EARNINGS_WEEK.map((d) => (
            <div key={d.day} className="flex items-center gap-3 py-1.5">
              <span className="w-9 text-[12px] font-bold text-muted">{d.day}</span>
              <div className="h-2.5 flex-1 overflow-hidden rounded-full bg-slate-100">
                <div
                  className="h-full rounded-full bg-brand-500"
                  style={{ width: `${(d.amount / max) * 100}%` }}
                />
              </div>
              <span className="tnum w-16 text-right text-[12.5px] font-bold">
                {fmtZAR(d.amount)}
              </span>
            </div>
          ))}
        </div>

        <h2 className="mt-5 mb-2 text-[15px] font-bold tracking-tight">Recent payouts</h2>
        <div className="card-soft divide-y divide-line">
          {[
            ['Move #4821 · Glenwood → Westville', 'Fri 12 Nov', 620],
            ['Move #4790 · Umhlanga → Pinetown', 'Thu 11 Nov', 1450],
            ['Move #4755 · Berea → Umgeni', 'Wed 10 Nov', 980],
          ].map(([title, when, amount]) => (
            <div key={String(title)} className="flex items-center justify-between py-3 px-3.5">
              <div className="min-w-0">
                <p className="truncate text-[13px] font-bold">{title}</p>
                <p className="text-[11.5px] text-muted">{when}</p>
              </div>
              <span className="tnum text-[13.5px] font-black text-[#07836f]">
                +{fmtZAR(Number(amount))}
              </span>
            </div>
          ))}
        </div>
        <div className="h-5" />
      </div>
      <BottomNav
        active="earnings"
        onChange={setDriverTab}
        items={[
          { id: 'home', label: 'Requests', icon: <Truck size={19} /> },
          { id: 'earnings', label: 'Earnings', icon: <Wallet size={19} /> },
          { id: 'profile', label: 'Profile', icon: <Avatar name={driver.name} size={19} /> },
        ]}
      />
    </div>
  )
}

/* ---------------------------------------------------------------- Profile */

function DriverProfile() {
  const { driver, setDriverTab, showToast } = useStore()
  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="min-h-0 flex-1 overflow-y-auto px-5">
        <h1 className="pt-1 pb-3 text-[25px] leading-tight font-black tracking-tight">Profile</h1>
        <div className="card flex items-center gap-3 p-4">
          <Avatar name={driver.name} size={54} online={driver.online} />
          <div className="flex-1">
            <p className="text-[16px] font-bold">{driver.name}</p>
            <p className="text-[12.5px] text-muted">
              {driver.vehicle} · {driver.plate}
            </p>
            <p className="mt-1 flex items-center gap-1 text-[12px] font-bold">
              <Star size={12} className="fill-amber text-amber" />
              {driver.rating} · {driver.trips.toLocaleString()} moves
            </p>
          </div>
        </div>

        <div className="card-soft mt-3 divide-y divide-line">
          {[
            ['Background check', 'Verified'],
            ['Driver licence', 'Verified'],
            ['Cargo insurance', 'Valid to Mar 2027'],
            ['Load securing course', 'Completed'],
          ].map(([label, value]) => (
            <div key={label} className="flex items-center justify-between py-3 px-3.5">
              <span className="text-[13px] font-semibold">{label}</span>
              <Badge tone="mint">{value}</Badge>
            </div>
          ))}
        </div>

        <div className="card-soft mt-3 divide-y divide-line">
          {['Payout settings', 'Vehicle documents', 'Notification preferences', 'Help & support'].map(
            (label) => (
              <button
                key={label}
                onClick={() => showToast(`${label} opened`)}
                className="press flex w-full items-center justify-between py-3.5 px-3.5 text-left"
              >
                <span className="text-[13px] font-semibold">{label}</span>
                <ChevronRight size={16} className="text-slate-300" />
              </button>
            ),
          )}
        </div>

        <Button
          full
          variant="outline"
          className="mt-4"
          onClick={() => showToast('Signed out')}
        >
          Sign out
        </Button>
        <div className="h-5" />
      </div>
      <BottomNav
        active="profile"
        onChange={setDriverTab}
        items={[
          { id: 'home', label: 'Requests', icon: <Truck size={19} /> },
          { id: 'earnings', label: 'Earnings', icon: <Wallet size={19} /> },
          { id: 'profile', label: 'Profile', icon: <Avatar name={driver.name} size={19} /> },
        ]}
      />
    </div>
  )
}

MVOEOF
mkdir -p "src/screens"
cat > "src/screens/DriverJob.tsx" <<'MVOEOF'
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

MVOEOF
mkdir -p "src/screens"
cat > "src/screens/DriverWaiting.tsx" <<'MVOEOF'
import { useEffect, useState } from 'react'
import { Clock, Hourglass, MapPin, Phone, X } from 'lucide-react'
import { Button, cn } from '../components/UI'
import { fmtZAR } from '../lib/geo'
import { useStore } from '../store'
import type { BidRequest } from '../lib/types'

export function DriverWaiting({
  request,
  onCancel,
  onAccepted,
}: {
  request: BidRequest
  onCancel: () => void
  onAccepted: () => void
}) {
  const { bidPrice, bidSent, selectQuote, setStage, driver, showToast } = useStore()
  const [secs, setSecs] = useState(0)

  useEffect(() => {
    const t = setInterval(() => setSecs((s) => s + 1), 1000)
    return () => clearInterval(t)
  }, [])

  const simulateAccept = () => {
    selectQuote({
      id: 'me',
      driverId: 'me',
      name: driver.name,
      rating: driver.rating,
      trips: driver.trips,
      vehicle: driver.vehicle,
      plate: driver.plate,
      price: bidPrice ?? request.budget,
      etaMin: 4,
      badge: 'Your bid',
      verified: true,
      isYou: true,
    })
    setStage('accepted')
    onAccepted()
    showToast('Customer accepted your price 🎉 Head to pickup')
  }

  return (
    <div className="flex min-h-0 flex-1 flex-col bg-white">
      <div className="flex items-center justify-between px-4 pt-1 pb-3">
        <button
          onClick={onCancel}
          className="press flex h-9 w-9 items-center justify-center rounded-full bg-slate-100 text-ink"
        >
          <X size={18} />
        </button>
        <h1 className="text-[17px] font-black tracking-tight">Price sent</h1>
        <span className="w-9" />
      </div>

      <div className="min-h-0 flex-1 overflow-y-auto px-5">
        <div className="flex flex-col items-center pt-8 text-center">
          <div className="relative flex h-24 w-24 items-center justify-center">
            <span className="absolute inset-0 animate-pulse-ring rounded-full bg-brand-200/70" />
            <span className="flex h-16 w-16 items-center justify-center rounded-full bg-brand-600 text-white shadow-[0_14px_30px_-14px_rgba(11,95,214,1)]">
              <Hourglass size={28} />
            </span>
          </div>
          <h2 className="mt-5 text-[21px] font-black tracking-tight">
            Waiting for the customer
          </h2>
          <p className="mt-1.5 max-w-[260px] text-[13px] text-muted">
            Your price of{' '}
            <span className="font-black text-ink">{fmtZAR(bidPrice ?? request.budget)}</span> is with{' '}
            {request.customer}. We&apos;ll let you know the moment they accept.
          </p>
          <div className="mt-3 flex items-center gap-1.5 rounded-full bg-slate-100 px-3 py-1.5 text-[12px] font-bold text-muted">
            <Clock size={12} /> Waiting {Math.floor(secs / 60)}:{String(secs % 60).padStart(2, '0')}
          </div>
        </div>

        <div className="card-soft mt-8 divide-y divide-line">
          <div className="flex items-center justify-between py-3 px-3.5">
            <span className="text-[12.5px] text-muted">Pickup</span>
            <span className="max-w-[60%] truncate text-[13px] font-bold">
              {request.from.address}
            </span>
          </div>
          <div className="flex items-center justify-between py-3 px-3.5">
            <span className="text-[12.5px] text-muted">Drop-off</span>
            <span className="max-w-[60%] truncate text-[13px] font-bold">
              {request.to.address}
            </span>
          </div>
          <div className="flex items-center justify-between py-3 px-3.5">
            <span className="text-[12.5px] text-muted">Distance</span>
            <span className="text-[13px] font-bold">{request.distance.toFixed(1)} km</span>
          </div>
          <div className="flex items-center justify-between py-3 px-3.5">
            <span className="text-[12.5px] text-muted">Your price</span>
            <span className="text-[15px] font-black text-brand-700">
              {fmtZAR(bidPrice ?? request.budget)}
            </span>
          </div>
        </div>

        <div className="mt-4 rounded-2xl border border-dashed border-brand-200 bg-brand-50/50 p-3.5">
          <p className="text-[11px] font-bold tracking-[0.12em] text-brand-600 uppercase">
            Demo control
          </p>
          <p className="mt-1 text-[12px] text-muted">
            In the live app the customer decides. Here you can simulate their answer.
          </p>
          <Button
            full
            size="sm"
            className="mt-2.5"
            variant={bidSent ? 'primary' : 'outline'}
            onClick={simulateAccept}
          >
            Simulate customer accepting
          </Button>
        </div>

        <div className="h-5" />
      </div>

      <div className="safe-b shrink-0 border-t border-line bg-white px-5 pt-3 pb-3">
        <Button full variant="outline" onClick={onCancel}>
          Cancel price
        </Button>
        <button
          onClick={() => showToast(`Calling ${request.customer}…`)}
          className={cn(
            'press mt-2 flex w-full items-center justify-center gap-2 py-2 text-[13px] font-bold text-brand-600',
          )}
        >
          <Phone size={14} /> Call customer
        </button>
        <p className="mt-1 flex items-center justify-center gap-1 text-[11px] text-muted">
          <MapPin size={11} /> {request.from.label} → {request.to.label}
        </p>
      </div>
    </div>
  )
}

MVOEOF
mkdir -p "src"
cat > "src/store.tsx" <<'MVOEOF'
import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from 'react'
import { PLACES, YOU_DRIVER } from './lib/data'
import { estimate } from './lib/geo'
import { backend, isLive, type StageName, type Unsubscribe } from './lib/backend'
import type { JobRow } from './lib/db.types'
import type {
  BidRequest,
  DriverProfile,
  JobRequest,
  Quote,
  Role,
  TripStage,
} from './lib/types'
import { useAuth } from './hooks/useAuth'

export type CustomerStep = 'home' | 'request' | 'offers' | 'tracking' | 'complete'
export type DriverTab = 'home' | 'earnings' | 'profile'
export type DriverMode = 'home' | 'bid' | 'waiting' | 'job'

export interface AppState {
  role: Role
  custStep: CustomerStep
  custTab: 'home' | 'activity' | 'messages' | 'account'
  driverTab: DriverTab
  driverMode: DriverMode
  driverRequest: BidRequest | null
  request: JobRequest
  quotes: Quote[]
  selected: Quote | null
  stage: TripStage
  driver: DriverProfile
  bidPrice: number | null
  bidSent: boolean
  toast: string | null
  rating: number
  tip: number
  jobId: string | null
  openJobs: BidRequest[]
  userId: string | null
  live: boolean
}

interface Ctx extends AppState {
  setRole: (r: Role) => void
  setCustStep: (s: CustomerStep) => void
  setCustTab: (t: string) => void
  setDriverTab: (t: string) => void
  setDriverMode: (m: DriverMode) => void
  setDriverRequest: (r: BidRequest | null) => void
  updateRequest: (patch: Partial<JobRequest>) => void
  addQuote: (q: Quote) => void
  selectQuote: (q: Quote | null) => void
  setStage: (s: TripStage) => void
  setDriver: (patch: Partial<DriverProfile>) => void
  setBidPrice: (n: number | null) => void
  setBidSent: (b: boolean) => void
  showToast: (m: string | null) => void
  setRating: (n: number) => void
  setTip: (n: number) => void
  resetTrip: () => void
  /* live actions */
  submitRequest: () => Promise<void>
  acceptQuote: (q: Quote) => Promise<void>
  sendBid: (price: number, note?: string, helpers?: number, jobId?: string) => Promise<void>
  advanceStage: (s: TripStage) => Promise<void>
  rateDriver: (rating: number, comment?: string) => Promise<void>
  refreshOpenJobs: () => Promise<void>
}

const StoreContext = createContext<Ctx | null>(null)

const initialRequest: JobRequest = {
  pickup: PLACES[0],
  dropoff: PLACES[1],
  items: [{ id: 'sofa', qty: 1 }],
  vehicleId: 'van',
  extras: [],
  when: 'now',
  payment: 'cash',
  budget: 0,
  notes: '',
  photos: 0,
}

const DB_TO_TRIP: Record<string, TripStage> = {
  booked: 'accepted',
  enroute: 'enroute',
  arrived: 'arrived',
  loading: 'loading',
  onway: 'onway',
  arrived_dest: 'arrivedDest',
  complete: 'complete',
  cancelled: 'complete',
}

const TRIP_TO_DB: Partial<Record<TripStage, StageName>> = {
  enroute: 'enroute',
  arrived: 'arrived',
  loading: 'loading',
  onway: 'onway',
  arrivedDest: 'arrived_dest',
  complete: 'complete',
}

export function jobToBidRequest(job: JobRow): BidRequest {
  const units = (job.items ?? []).reduce((sum, i) => sum + (i.qty ?? 1), 0)
  return {
    id: job.id,
    from: job.pickup,
    to: job.dropoff,
    items: (job.items ?? []).map((i) => `${i.id} ×${i.qty}`),
    distance: Number(job.distance_km ?? 0),
    budget: Number(job.budget ?? 0),
    agreedPrice: job.agreed_price ? Number(job.agreed_price) : undefined,
    size: units > 8 ? 'Heavy' : units > 3 ? 'Medium' : 'Small',
    posted: 'just now',
    customer: 'MOVO customer',
    customerRating: 5,
  }
}

export function StoreProvider({ children }: { children: ReactNode }) {
  const { user, profile } = useAuth()

  const [state, setState] = useState<AppState>({
    role: 'customer',
    custStep: 'home',
    custTab: 'home',
    driverTab: 'home',
    driverMode: 'home',
    driverRequest: null,
    request: initialRequest,
    quotes: [],
    selected: null,
    stage: 'accepted',
    driver: YOU_DRIVER,
    bidPrice: null,
    bidSent: false,
    toast: null,
    rating: 0,
    tip: 0,
    jobId: null,
    openJobs: [],
    userId: null,
    live: isLive,
  })

  const unsubQuotes = useRef<Unsubscribe | null>(null)
  const unsubJob = useRef<Unsubscribe | null>(null)
  const unsubOpen = useRef<Unsubscribe | null>(null)
  const unsubBids = useRef<Map<string, Unsubscribe>>(new Map())

  useEffect(() => {
    setState((s) => ({ ...s, userId: user?.id ?? null }))
  }, [user?.id])

  // keep the local driver profile in sync with the Supabase profile
  useEffect(() => {
    if (!profile) return
    setState((s) => ({
      ...s,
      role: profile.role === 'driver' ? 'driver' : 'customer',
      driver: {
        ...s.driver,
        id: profile.id,
        name: profile.full_name ?? s.driver.name,
        rating: Number(profile.rating),
        trips: profile.trips_count,
        vehicle: profile.vehicle ?? s.driver.vehicle,
        plate: profile.plate ?? s.driver.plate,
        verified: profile.verified,
        earningsToday: Number(profile.earnings_today),
        online: profile.online,
      },
    }))
  }, [profile])

  const setRole = useCallback((role: Role) => setState((s) => ({ ...s, role })), [])
  const setCustStep = useCallback(
    (custStep: CustomerStep) => setState((s) => ({ ...s, custStep })),
    [],
  )
  const setCustTab = useCallback(
    (t: string) => setState((s) => ({ ...s, custTab: t as AppState['custTab'] })),
    [],
  )
  const setDriverTab = useCallback(
    (t: string) => setState((s) => ({ ...s, driverTab: t as DriverTab })),
    [],
  )
  const setDriverMode = useCallback(
    (driverMode: DriverMode) => setState((s) => ({ ...s, driverMode })),
    [],
  )
  const setDriverRequest = useCallback(
    (driverRequest: BidRequest | null) => setState((s) => ({ ...s, driverRequest })),
    [],
  )
  const updateRequest = useCallback(
    (p: Partial<JobRequest>) => setState((s) => ({ ...s, request: { ...s.request, ...p } })),
    [],
  )
  const addQuote = useCallback(
    (q: Quote) =>
      setState((s) =>
        s.quotes.some((x) => x.id === q.id) ? s : { ...s, quotes: [...s.quotes, q] },
      ),
    [],
  )
  const selectQuote = useCallback(
    (selected: Quote | null) => setState((s) => ({ ...s, selected })),
    [],
  )
  const setStage = useCallback((stage: TripStage) => setState((s) => ({ ...s, stage })), [])
  const setDriver = useCallback(
    (p: Partial<DriverProfile>) => setState((s) => ({ ...s, driver: { ...s.driver, ...p } })),
    [],
  )
  const setBidPrice = useCallback(
    (bidPrice: number | null) => setState((s) => ({ ...s, bidPrice })),
    [],
  )
  const setBidSent = useCallback((bidSent: boolean) => setState((s) => ({ ...s, bidSent })), [])
  const showToast = useCallback((toast: string | null) => setState((s) => ({ ...s, toast })), [])
  const setRating = useCallback((rating: number) => setState((s) => ({ ...s, rating })), [])
  const setTip = useCallback((tip: number) => setState((s) => ({ ...s, tip })), [])
  const resetTrip = useCallback(
    () =>
      setState((s) => ({
        ...s,
        quotes: [],
        selected: null,
        stage: 'accepted',
        rating: 0,
        tip: 0,
        bidSent: false,
        bidPrice: null,
      })),
    [],
  )

  /* ------------------------------------------------------------- live actions */

  const watchJob = useCallback((jobId: string) => {
    if (unsubBids.current.has(jobId)) return
    const unsub = backend.subscribeJob(jobId, (job) => {
      setState((s) => {
        const tripStage = DB_TO_TRIP[job.status]
        const next: AppState = { ...s, stage: tripStage ?? s.stage }
        if (job.driver_id && job.driver_id === s.userId) {
          next.driverMode = 'job'
          next.driverRequest = next.driverRequest ?? jobToBidRequest(job)
        }
        return next
      })
    })
    unsubBids.current.set(jobId, unsub)
  }, [])

  const submitRequest = useCallback(async () => {
    if (!isLive) {
      setState((s) => ({ ...s, custStep: 'offers' }))
      return
    }
    const userId = state.userId
    if (!userId) {
      showToast('Sign in to request a mover')
      return
    }
    const est = estimate(state.request)
    const jobId = await backend.createJob(userId, state.request, est.distanceKm)
    setState((s) => ({ ...s, jobId, quotes: [], custStep: 'offers' }))

    unsubQuotes.current?.()
    unsubQuotes.current = backend.subscribeQuotes(jobId, (q) => addQuote(q))
    const existing = await backend.listQuotes(jobId)
    existing.forEach(addQuote)
    watchJob(jobId)
  }, [state.request, state.userId, addQuote, showToast, watchJob])

  const acceptQuote = useCallback(
    async (q: Quote) => {
      if (isLive && q.id !== 'me') {
        try {
          await backend.acceptQuote(q.id)
        } catch (e) {
          showToast(e instanceof Error ? e.message : 'Could not book that mover')
          return
        }
      }
      selectQuote(q)
      setStage('accepted')
      setState((s) => ({ ...s, custStep: 'tracking' }))
      if (isLive && state.jobId) {
        unsubJob.current?.()
        unsubJob.current = backend.subscribeJob(state.jobId, (job) => {
          const tripStage = DB_TO_TRIP[job.status]
          if (tripStage) setStage(tripStage)
        })
      }
    },
    [selectQuote, setStage, showToast, state.jobId],
  )

  const sendBid = useCallback(
    async (price: number, note?: string, helpers?: number, jobIdOverride?: string) => {
      setBidPrice(price)
      setBidSent(true)
      const targetJob = jobIdOverride ?? state.jobId
      if (!isLive || !targetJob || !state.userId) return
      await backend.sendQuote({
        jobId: targetJob,
        driverId: state.userId,
        price,
        etaMinutes: 4,
        note,
        helpers,
      })
      watchJob(targetJob)
    },
    [setBidPrice, setBidSent, state.jobId, state.userId, watchJob],
  )

  const advanceStage = useCallback(
    async (stage: TripStage) => {
      setStage(stage)
      if (!isLive || !state.jobId) return
      const dbStage = TRIP_TO_DB[stage]
      if (!dbStage) return
      try {
        await backend.setStage(state.jobId, dbStage)
      } catch (e) {
        showToast(e instanceof Error ? e.message : 'Could not update the trip')
      }
    },
    [setStage, state.jobId, showToast],
  )

  const rateDriver = useCallback(
    async (ratingValue: number, comment?: string) => {
      setRating(ratingValue)
      if (!isLive || !state.jobId || !state.selected) return
      try {
        await backend.rateJob(state.jobId, state.selected.driverId, ratingValue, comment)
        showToast('Thanks for rating your mover')
      } catch {
        /* offline */
      }
    },
    [setRating, state.jobId, state.selected, showToast],
  )

  const refreshOpenJobs = useCallback(async () => {
    if (!isLive) return
    const jobs = await backend.listOpenJobs()
    setState((s) => ({ ...s, openJobs: jobs.map(jobToBidRequest) }))
  }, [])

  // live: keep an eye on newly posted jobs so drivers see them instantly
  useEffect(() => {
    if (!isLive) return
    refreshOpenJobs()
    unsubOpen.current = backend.subscribeOpenJobs((job) => {
      setState((s) =>
        s.openJobs.some((j) => j.id === job.id)
          ? s
          : { ...s, openJobs: [jobToBidRequest(job), ...s.openJobs] },
      )
    })
    return () => {
      unsubOpen.current?.()
    }
  }, [refreshOpenJobs])

  // cleanup subscriptions on unmount
  useEffect(
    () => () => {
      unsubQuotes.current?.()
      unsubJob.current?.()
      unsubOpen.current?.()
      unsubBids.current.forEach((u) => u())
      unsubBids.current.clear()
    },
    [],
  )

  const value = useMemo<Ctx>(
    () => ({
      ...state,
      setRole,
      setCustStep,
      setCustTab,
      setDriverTab,
      setDriverMode,
      setDriverRequest,
      updateRequest,
      addQuote,
      selectQuote,
      setStage,
      setDriver,
      setBidPrice,
      setBidSent,
      showToast,
      setRating,
      setTip,
      resetTrip,
      submitRequest,
      acceptQuote,
      sendBid,
      advanceStage,
      rateDriver,
      refreshOpenJobs,
    }),
    [
      state,
      setRole,
      setCustStep,
      setCustTab,
      setDriverTab,
      setDriverMode,
      setDriverRequest,
      updateRequest,
      addQuote,
      selectQuote,
      setStage,
      setDriver,
      setBidPrice,
      setBidSent,
      showToast,
      setRating,
      setTip,
      resetTrip,
      submitRequest,
      acceptQuote,
      sendBid,
      advanceStage,
      rateDriver,
      refreshOpenJobs,
    ],
  )

  return <StoreContext.Provider value={value}>{children}</StoreContext.Provider>
}

export function useStore() {
  const ctx = useContext(StoreContext)
  if (!ctx) throw new Error('useStore must be used inside StoreProvider')
  return ctx
}

MVOEOF
mkdir -p "src"
cat > "src/index.css" <<'MVOEOF'
@import "tailwindcss";

@theme {
  --font-sans: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue",
    "Noto Sans", Arial, sans-serif;

  --color-brand-50: #eff5ff;
  --color-brand-100: #dbe9ff;
  --color-brand-200: #bfd7ff;
  --color-brand-300: #93bbff;
  --color-brand-400: #5f98ff;
  --color-brand-500: #3479ff;
  --color-brand-600: #0b5fd6;
  --color-brand-700: #0a4ca8;
  --color-brand-800: #0d3f84;
  --color-brand-900: #10356b;
  --color-brand-950: #081f41;

  --color-ink: #0b1524;
  --color-ink-2: #1b2a3d;
  --color-muted: #64748b;
  --color-line: #e6edf6;

  --color-mint: #00c2a8;
  --color-amber: #ffb020;
  --color-coral: #f2506e;
}

@layer base {
  * {
    -webkit-tap-highlight-color: transparent;
  }
  html,
  body,
  #root {
    height: 100%;
  }
  body {
    margin: 0;
    background: #eaf0fa;
    color: var(--color-ink);
    font-family: var(--font-sans);
    -webkit-font-smoothing: antialiased;
    overscroll-behavior: none;
  }
  button {
    font-family: inherit;
  }
  input,
  select,
  textarea {
    font-family: inherit;
  }
  ::-webkit-scrollbar {
    width: 0;
    height: 0;
  }
}

@layer components {
  .card {
    border-radius: 1.25rem;
    background: #fff;
    box-shadow:
      0 1px 2px rgba(8, 31, 65, 0.04),
      0 8px 24px -12px rgba(8, 31, 65, 0.18);
  }
  .card-soft {
    border-radius: 1.25rem;
    background: #fff;
    border: 1px solid var(--color-line);
  }
  .hairline {
    border-bottom: 1px solid var(--color-line);
  }
  .press {
    transition:
      transform 0.12s ease,
      opacity 0.12s ease;
  }
  .press:active {
    transform: scale(0.97);
    opacity: 0.92;
  }
  .btn-primary {
    background-image: linear-gradient(135deg, #3479ff 0%, #0b5fd6 55%, #0a4ca8 100%);
    color: #fff;
    box-shadow: 0 10px 22px -10px rgba(11, 95, 214, 0.75);
  }
  .btn-dark {
    background: #0b1524;
    color: #fff;
  }
  .input-field {
    width: 100%;
    border-radius: 0.875rem;
    border: 1px solid var(--color-line);
    background: #f6f9fe;
    padding: 0.75rem 0.875rem;
    font-size: 0.9375rem;
    color: var(--color-ink);
    outline: none;
  }
  .input-field:focus {
    border-color: var(--color-brand-400);
    background: #fff;
    box-shadow: 0 0 0 3px rgba(52, 121, 255, 0.12);
  }
  .sheet-shadow {
    box-shadow: 0 -12px 40px -12px rgba(8, 31, 65, 0.35);
  }
  .scroll-x {
    display: flex;
    gap: 0.625rem;
    overflow-x: auto;
    scrollbar-width: none;
  }
  .no-scrollbar::-webkit-scrollbar {
    display: none;
  }
}

@layer utilities {
  .tnum {
    font-variant-numeric: tabular-nums;
  }
  .safe-b {
    padding-bottom: env(safe-area-inset-bottom, 0px);
  }
}

@media (max-width: 640px) {
  .phone-shell {
    padding: 0 !important;
  }
  .phone-screen {
    border-radius: 0 !important;
  }
}

@keyframes pulse-ring {
  0% {
    transform: scale(0.6);
    opacity: 0.55;
  }
  70% {
    transform: scale(2.1);
    opacity: 0;
  }
  100% {
    transform: scale(2.1);
    opacity: 0;
  }
}
.animate-pulse-ring {
  animation: pulse-ring 2s cubic-bezier(0.22, 0.61, 0.36, 1) infinite;
  transform-origin: center;
}

@keyframes slide-up {
  from {
    transform: translateY(14px);
    opacity: 0;
  }
  to {
    transform: translateY(0);
    opacity: 1;
  }
}
.animate-slide-up {
  animation: slide-up 0.32s cubic-bezier(0.22, 0.61, 0.36, 1) both;
}

@keyframes pop-in {
  0% {
    transform: scale(0.85);
    opacity: 0;
  }
  60% {
    transform: scale(1.03);
  }
  100% {
    transform: scale(1);
    opacity: 1;
  }
}
.animate-pop-in {
  animation: pop-in 0.34s cubic-bezier(0.22, 0.61, 0.36, 1) both;
}

@keyframes dash {
  to {
    stroke-dashoffset: -40;
  }
}
.animate-dash {
  animation: dash 1.1s linear infinite;
}

@keyframes toast-in {
  from {
    transform: translate(-50%, 24px);
    opacity: 0;
  }
  to {
    transform: translate(-50%, 0);
    opacity: 1;
  }
}
.animate-toast-in {
  animation: toast-in 0.28s cubic-bezier(0.22, 0.61, 0.36, 1) both;
}

@keyframes shimmer {
  100% {
    transform: translateX(100%);
  }
}
.shimmer {
  position: relative;
  overflow: hidden;
}
.shimmer::after {
  content: "";
  position: absolute;
  inset: 0;
  transform: translateX(-100%);
  background: linear-gradient(
    90deg,
    rgba(255, 255, 255, 0) 0%,
    rgba(255, 255, 255, 0.55) 50%,
    rgba(255, 255, 255, 0) 100%
  );
  animation: shimmer 1.4s infinite;
}

MVOEOF
mkdir -p "."
cat > "index.html" <<'MVOEOF'
<!doctype html>
<html lang="en">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
    <meta name="theme-color" content="#0B5FD6" />
    <title>MOVO — Move anything, like Uber</title>
  </head>
  <body>
    <div id="root"></div>
    <script type="module" src="/src/main.tsx"></script>
  </body>
</html>

MVOEOF
mkdir -p "."
cat > "package.json" <<'MVOEOF'
{
  "name": "movo",
  "private": true,
  "version": "0.0.0",
  "type": "module",
  "scripts": {
    "dev": "vite",
    "build": "tsc -b && vite build",
    "lint": "oxlint",
    "preview": "vite preview"
  },
  "dependencies": {
    "@supabase/supabase-js": "^2.109.0",
    "lucide-react": "^1.89.0",
    "react": "^19.3.1",
    "react-dom": "^19.3.1"
  },
  "devDependencies": {
    "@tailwindcss/vite": "^4.3.5",
    "@types/node": "^26.6.6",
    "@types/react": "^19.3.0",
    "@types/react-dom": "^19.3.0",
    "@vitejs/plugin-react": "^6.3.0",
    "oxlint": "^1.94.0",
    "tailwindcss": "^4.3.5",
    "typescript": "~7.0.2",
    "vite": "^8.4.0"
  }
}

MVOEOF
mkdir -p "."
cat > "tsconfig.json" <<'MVOEOF'
{
  "files": [],
  "references": [
    { "path": "./tsconfig.app.json" },
    { "path": "./tsconfig.node.json" }
  ]
}

MVOEOF
mkdir -p "."
cat > "tsconfig.app.json" <<'MVOEOF'
{
  "compilerOptions": {
    "tsBuildInfoFile": "./node_modules/.tmp/tsconfig.app.tsbuildinfo",
    "target": "es2023",
    "lib": ["ES2023", "DOM"],
    "module": "esnext",
    "types": ["vite/client"],
    "allowArbitraryExtensions": true,
    "skipLibCheck": true,

    /* Bundler mode */
    "moduleResolution": "bundler",
    "allowImportingTsExtensions": true,
    "verbatimModuleSyntax": true,
    "moduleDetection": "force",
    "noEmit": true,
    "jsx": "react-jsx",

    /* Linting */
    "noUnusedLocals": true,
    "noUnusedParameters": true,
    "erasableSyntaxOnly": true,
    "noFallthroughCasesInSwitch": true
  },
  "include": ["src"]
}

MVOEOF
mkdir -p "."
cat > "tsconfig.node.json" <<'MVOEOF'
{
  "compilerOptions": {
    "tsBuildInfoFile": "./node_modules/.tmp/tsconfig.node.tsbuildinfo",
    "target": "es2023",
    "lib": ["ES2023"],
    "types": ["node"],
    "skipLibCheck": true,

    /* Bundler mode */
    "module": "nodenext",
    "allowImportingTsExtensions": true,
    "verbatimModuleSyntax": true,
    "moduleDetection": "force",
    "noEmit": true,

    /* Linting */
    "noUnusedLocals": true,
    "noUnusedParameters": true,
    "erasableSyntaxOnly": true,
    "noFallthroughCasesInSwitch": true
  },
  "include": ["vite.config.ts"]
}

MVOEOF
mkdir -p "."
cat > "vite.config.ts" <<'MVOEOF'
import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'

export default defineConfig({
  plugins: [react(), tailwindcss()],
  server: {
    host: '0.0.0.0',
    port: 5173,
    allowedHosts: true,
  },
})

MVOEOF
mkdir -p "supabase"
cat > "supabase/schema.sql" <<'MVOEOF'
-- =============================================================
--  MOVO — Supabase schema  (free tier)
--  Run this in: Supabase Dashboard → SQL Editor → New query → Run
--  Safe to re-run: every statement is idempotent.
-- =============================================================

create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------
-- 1. TYPES
-- ---------------------------------------------------------------
do $$ begin
  create type public.user_role as enum ('customer', 'driver');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.job_status as enum (
    'requested', 'quoted', 'booked', 'enroute', 'arrived',
    'loading', 'onway', 'arrived_dest', 'complete', 'cancelled'
  );
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.quote_status as enum ('pending', 'accepted', 'declined', 'withdrawn');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.payment_method as enum ('cash', 'card', 'eft');
exception when duplicate_object then null; end $$;

-- ---------------------------------------------------------------
-- 2. TABLES
-- ---------------------------------------------------------------
create table if not exists public.profiles (
  id             uuid primary key references auth.users on delete cascade,
  role           public.user_role not null default 'customer',
  full_name      text,
  phone          text,
  avatar_url     text,
  rating         numeric(2,1) not null default 5.0,
  trips_count    integer not null default 0,
  vehicle        text,
  plate          text,
  verified       boolean not null default false,
  online         boolean not null default false,
  earnings_today numeric(10,2) not null default 0,
  created_at     timestamptz not null default now()
);

create table if not exists public.jobs (
  id             uuid primary key default gen_random_uuid(),
  customer_id    uuid not null references public.profiles(id) on delete cascade,
  driver_id      uuid references public.profiles(id) on delete set null,
  pickup         jsonb not null,
  dropoff        jsonb not null,
  items          jsonb not null default '[]'::jsonb,
  vehicle_id     text not null,
  extras         jsonb not null default '[]'::jsonb,
  scheduled_for  timestamptz,
  payment_method public.payment_method not null default 'cash',
  budget         numeric(10,2) not null default 0,
  notes          text,
  photos         text[] not null default '{}',
  status         public.job_status not null default 'requested',
  agreed_price   numeric(10,2),
  tip            numeric(10,2) not null default 0,
  distance_km    numeric(6,2),
  created_at     timestamptz not null default now()
);

create table if not exists public.quotes (
  id           uuid primary key default gen_random_uuid(),
  job_id       uuid not null references public.jobs(id) on delete cascade,
  driver_id    uuid not null references public.profiles(id) on delete cascade,
  price        numeric(10,2) not null check (price > 0),
  eta_minutes  integer not null default 5,
  note         text,
  helpers      integer not null default 0,
  status       public.quote_status not null default 'pending',
  created_at   timestamptz not null default now(),
  unique (job_id, driver_id)
);

create table if not exists public.job_events (
  id         bigserial primary key,
  job_id     uuid not null references public.jobs(id) on delete cascade,
  actor_id   uuid references public.profiles(id) on delete set null,
  stage      text not null,
  note       text,
  created_at timestamptz not null default now()
);

create table if not exists public.messages (
  id         uuid primary key default gen_random_uuid(),
  job_id     uuid not null references public.jobs(id) on delete cascade,
  sender_id  uuid not null references public.profiles(id) on delete cascade,
  body       text not null check (length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);

create table if not exists public.reviews (
  id           uuid primary key default gen_random_uuid(),
  job_id       uuid not null references public.jobs(id) on delete cascade,
  reviewer_id  uuid not null references public.profiles(id) on delete cascade,
  reviewee_id  uuid not null references public.profiles(id) on delete cascade,
  rating       integer not null check (rating between 1 and 5),
  comment      text,
  created_at   timestamptz not null default now(),
  unique (job_id, reviewer_id)
);

create index if not exists jobs_customer_idx on public.jobs (customer_id, created_at desc);
create index if not exists jobs_driver_idx   on public.jobs (driver_id, created_at desc);
create index if not exists jobs_status_idx   on public.jobs (status, created_at desc);
create index if not exists quotes_job_idx    on public.quotes (job_id, price);
create index if not exists events_job_idx    on public.job_events (job_id, created_at);
create index if not exists messages_job_idx  on public.messages (job_id, created_at);

-- ---------------------------------------------------------------
-- 3. AUTO PROFILE ON SIGN-UP
-- ---------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, role, vehicle, plate)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1)),
    coalesce((new.raw_user_meta_data->>'role')::public.user_role, 'customer'),
    new.raw_user_meta_data->>'vehicle',
    new.raw_user_meta_data->>'plate'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------
-- 4. FUNCTIONS (atomic quote acceptance + trip completion)
-- ---------------------------------------------------------------
create or replace function public.accept_quote(p_quote uuid)
returns public.jobs
language plpgsql security definer set search_path = public
as $$
declare
  q public.quotes;
  j public.jobs;
begin
  select * into q from public.quotes where id = p_quote for update;
  if q is null then raise exception 'quote not found'; end if;

  select * into j from public.jobs where id = q.job_id for update;
  if auth.uid() is distinct from j.customer_id then
    raise exception 'only the customer can accept a quote';
  end if;

  -- first accepted quote wins, everyone else is declined
  update public.quotes set status = 'declined'
    where job_id = j.id and id <> p_quote and status = 'pending';

  update public.quotes set status = 'accepted' where id = p_quote;
  update public.jobs
    set driver_id = q.driver_id, agreed_price = q.price, status = 'booked'
    where id = j.id;

  insert into public.job_events (job_id, actor_id, stage, note)
  values (j.id, auth.uid(), 'accepted', 'Customer booked ' || q.price::text);

  return j;
end;
$$;

create or replace function public.set_job_stage(p_job uuid, p_stage text)
returns public.jobs
language plpgsql security definer set search_path = public
as $$
declare
  j public.jobs;
  allowed text[] := array['enroute','arrived','loading','onway','arrived_dest','complete','cancelled'];
begin
  select * into j from public.jobs where id = p_job for update;
  if j is null then raise exception 'job not found'; end if;
  if auth.uid() is distinct from j.customer_id and auth.uid() is distinct from j.driver_id then
    raise exception 'not your job';
  end if;
  if not (p_stage = any(allowed)) then raise exception 'bad stage'; end if;

  update public.jobs set status = p_stage::public.job_status where id = j.id;
  insert into public.job_events (job_id, actor_id, stage, note)
  values (j.id, auth.uid(), p_stage, null);

  return j;
end;
$$;

create or replace function public.rate_job(
  p_job uuid, p_reviewee uuid, p_rating integer, p_comment text
)
returns public.reviews
language plpgsql security definer set search_path = public
as $$
declare
  j public.jobs;
  r public.reviews;
begin
  select * into j from public.jobs where id = p_job;
  if j is null then raise exception 'job not found'; end if;
  if auth.uid() is distinct from j.customer_id and auth.uid() is distinct from j.driver_id then
    raise exception 'not your job';
  end if;

  insert into public.reviews (job_id, reviewer_id, reviewee_id, rating, comment)
  values (p_job, auth.uid(), p_reviewee, p_rating, p_comment)
  on conflict (job_id, reviewer_id) do update
    set rating = excluded.rating, comment = excluded.comment
  returning * into r;

  update public.profiles
    set rating = (select round(avg(rating)::numeric, 1) from public.reviews where reviewee_id = p_reviewee)
    where id = p_reviewee;

  return r;
end;
$$;

-- driver earnings + trip count when a job completes
create or replace function public.on_job_complete()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if new.status = 'complete' and old.status is distinct from 'complete' then
    update public.profiles
      set trips_count = trips_count + 1,
          earnings_today = earnings_today + coalesce(new.agreed_price, 0) * 0.88
      where id = new.driver_id;
  end if;
  return new;
end;
$$;

drop trigger if exists job_complete_trg on public.jobs;
create trigger job_complete_trg
  after update on public.jobs
  for each row execute function public.on_job_complete();

-- ---------------------------------------------------------------
-- 5. ROW LEVEL SECURITY
-- ---------------------------------------------------------------
alter table public.profiles  enable row level security;
alter table public.jobs      enable row level security;
alter table public.quotes    enable row level security;
alter table public.job_events enable row level security;
alter table public.messages  enable row level security;
alter table public.reviews   enable row level security;

-- profiles: everyone can read, you can update your own
drop policy if exists "profiles are public" on public.profiles;
create policy "profiles are public" on public.profiles
  for select using (true);

drop policy if exists "update own profile" on public.profiles;
create policy "update own profile" on public.profiles
  for update using (auth.uid() = id) with check (auth.uid() = id);

-- jobs: customer sees own, driver sees own + open jobs
drop policy if exists "read my jobs" on public.jobs;
create policy "read my jobs" on public.jobs
  for select using (
    customer_id = auth.uid()
    or driver_id = auth.uid()
    or status in ('requested', 'quoted')
  );

drop policy if exists "customer creates jobs" on public.jobs;
create policy "customer creates jobs" on public.jobs
  for insert with check (customer_id = auth.uid());

drop policy if exists "drivers update jobs" on public.jobs;
create policy "drivers update jobs" on public.jobs
  for update using (driver_id = auth.uid() or customer_id = auth.uid());

-- quotes: customer reads quotes on their job, drivers manage their own
drop policy if exists "read quotes on my job" on public.quotes;
create policy "read quotes on my job" on public.quotes
  for select using (
    exists (select 1 from public.jobs j where j.id = job_id and j.customer_id = auth.uid())
    or driver_id = auth.uid()
  );

drop policy if exists "drivers send quotes" on public.quotes;
create policy "drivers send quotes" on public.quotes
  for insert with check (driver_id = auth.uid());

drop policy if exists "drivers update own quote" on public.quotes;
create policy "drivers update own quote" on public.quotes
  for update using (driver_id = auth.uid());

-- job events: both parties on the job
drop policy if exists "read events on my job" on public.job_events;
create policy "read events on my job" on public.job_events
  for select using (
    exists (select 1 from public.jobs j where j.id = job_id
            and (j.customer_id = auth.uid() or j.driver_id = auth.uid()))
  );

drop policy if exists "write events on my job" on public.job_events;
create policy "write events on my job" on public.job_events
  for insert with check (
    exists (select 1 from public.jobs j where j.id = job_id
            and (j.customer_id = auth.uid() or j.driver_id = auth.uid()))
  );

-- messages: both parties
drop policy if exists "read messages on my job" on public.messages;
create policy "read messages on my job" on public.messages
  for select using (
    exists (select 1 from public.jobs j where j.id = job_id
            and (j.customer_id = auth.uid() or j.driver_id = auth.uid()))
  );

drop policy if exists "send messages on my job" on public.messages;
create policy "send messages on my job" on public.messages
  for insert with check (
    sender_id = auth.uid()
    and exists (select 1 from public.jobs j where j.id = job_id
                and (j.customer_id = auth.uid() or j.driver_id = auth.uid()))
  );

-- reviews: public read, parties write
drop policy if exists "reviews are public" on public.reviews;
create policy "reviews are public" on public.reviews for select using (true);

drop policy if exists "write own review" on public.reviews;
create policy "write own review" on public.reviews
  for insert with check (reviewer_id = auth.uid());

-- ---------------------------------------------------------------
-- 6. REALTIME (live driver bids + live trip updates)
-- ---------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['quotes','jobs','job_events','messages'] loop
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception when duplicate_object then null;
    end;
  end loop;
end $$;

-- ---------------------------------------------------------------
-- 7. STORAGE (job photos) — public bucket
-- ---------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('job-photos', 'job-photos', true)
on conflict (id) do nothing;

drop policy if exists "public read job photos" on storage.objects;
create policy "public read job photos" on storage.objects
  for select using (bucket_id = 'job-photos');

drop policy if exists "auth upload job photos" on storage.objects;
create policy "auth upload job photos" on storage.objects
  for insert with check (bucket_id = 'job-photos' and auth.uid() is not null);

-- ---------------------------------------------------------------
-- 8. SEED: a few verified drivers so the marketplace isn't empty
-- ---------------------------------------------------------------
insert into public.profiles (id, full_name, role, rating, trips_count, vehicle, plate, verified)
values
  ('11111111-1111-1111-1111-111111111111', 'Sipho N.',  'driver', 4.9, 1240, '8m truck',  'CA 482 921', true),
  ('22222222-2222-2222-2222-222222222222', 'Andile M.', 'driver', 4.9,  612, 'Panel van',  'CJ 117 443', true),
  ('33333333-3333-3333-3333-333333333333', 'Riaan V.', 'driver', 5.0,   87, 'Bakkie',    'CA 903 118', true),
  ('44444444-4444-4444-4444-444444444444', 'Zanele K.', 'driver', 4.8, 2030, '14m truck', 'CA 220 776', true),
  ('55555555-5555-5555-5555-555555555555', 'Ethan P.',  'driver', 4.9,  455, 'Eco van',   'CJ 660 204', true)
on conflict (id) do nothing;

-- =============================================================
--  DONE. Now: Authentication → Providers → Email (enable)
--  and Authentication → URL Configuration → set your Site URL.
-- =============================================================

MVOEOF
mkdir -p "."
cat > ".env.example" <<'MVOEOF'
# ------------------------------------------------------------------
#  MOVO environment variables
#  Copy this file to  .env.local  and fill in the values from your
#  Supabase project:  Dashboard → Project Settings → API
# ------------------------------------------------------------------

# Your Supabase project URL  (https://xxxxxxxxxxxx.supabase.co)
VITE_SUPABASE_URL=https://your-project-ref.supabase.co

# The "anon / publishable" public key  (safe to ship in the browser)
VITE_SUPABASE_ANON_KEY=your-anon-public-key

# Set to "true" to force the offline demo mode even if Supabase is set up.
# VITE_DEMO_MODE=false

MVOEOF
mkdir -p "."
cat > ".gitignore" <<'MVOEOF'
# dependencies
node_modules
.pnp
.pnp.js

# testing
coverage

# production
dist
dist-ssr
*.local

# environment variables (NEVER commit these)
.env
.env.local
.env.*.local

# logs
logs
*.log
npm-debug.log*
yarn-debug.log*
yarn-error.log*
pnpm-debug.log*
lerna-debug.log*

# editor / os
.vscode/*
!.vscode/extensions.json
.idea
.DS_Store
*.suo
*.ntvs*
*.njsproj
*.sln
*.sw?

# vercel
.vercel

# misc
.movo-dev.log

MVOEOF
mkdir -p "."
cat > "vercel.json" <<'MVOEOF'
{
  "$schema": "https://openapi.vercel.sh/vercel.json",
  "rewrites": [{ "source": "/(.*)", "destination": "/index.html" }],
  "headers": [
    {
      "source": "/assets/(.*)",
      "headers": [{ "key": "Cache-Control", "value": "public, max-age=31536000, immutable" }]
    }
  ]
}

MVOEOF
mkdir -p ".github/workflows"
cat > ".github/workflows/ci.yml" <<'MVOEOF'
name: CI

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: 20
          cache: npm
      - run: npm ci
      - run: npm run build
      - name: Upload build artifact
        uses: actions/upload-artifact@v4
        with:
          name: dist
          path: dist
          retention-days: 7

MVOEOF
mkdir -p "."
cat > "README.md" <<'MVOEOF'
# MOVO — Move anything. Like Uber.

A working prototype of **MOVO**: an Uber-style marketplace for moving furniture, hardware,
rubble and big packages. Customers post a job, set their own budget, nearby drivers send their
own price, and the customer compares and picks the one they want. From then on it behaves
exactly like an Uber trip: live tracking, ETA, arrival, rating and receipt.

Theme: **blue & white**, Uber-inspired (big pill CTAs, sheet-based flows, live progress bar,
dark map with a blue route).

---

## Two run modes

| Mode | When | Backend |
|---|---|---|
| **Demo** | no `.env.local` | fake drivers/quotes, everything in-browser, works offline |
| **Live** | `.env.local` has your Supabase keys | real accounts, real DB, **Supabase Realtime** pushes bids and trip updates between two browsers |

👉 **Go-live instructions: [`DEPLOY.md`](./DEPLOY.md)** (VS Code → GitHub → Supabase → Vercel)

---

## Run it

```bash
npm install
npm run dev      # http://localhost:5173  (demo mode)
```

Live mode:

```bash
cp .env.example .env.local     # paste your Supabase URL + anon key
npm run dev
```

Production build:

```bash
npm run build && npm run preview
```


---

## The two sides (they talk to each other)

Use the **Customer / Driver** switch at the top (desktop: left panel, mobile: top bar).

**Customer flow**
1. **Home** — set pickup & drop-off (Durban suburbs), see a live price estimate.
2. **Book a mover** — pick items (sofa, fridge, rubble load, boxes…), quantity steppers,
   vehicle size (bakkie → 14m truck), extras (straps, blankets, extra helper, hoist, stairs),
   timing, payment method, notes + photos, and a **budget slider** with a suggested market range.
3. **Compare & choose** — quotes arrive one by one (like real driver pings). Sort by
   recommended / cheapest / fastest. See each mover's rating, badge, vehicle, ETA, price and
   whether they are over your budget. Tap **Profile** for on-time %, damage-free %, reviews,
   verification and insurance.
4. **Live trip** — animated map with the truck moving along the route, Uber-style progress bar,
   step timeline (Confirmed → On the way → Arrived → Loading → On the way → Arrived), live ETA,
   call / message / share trip / SOS.
5. **Receipt** — breakdown, tip the driver, rate 1–5 stars.

**Driver flow**
1. **Requests** — go online, see the earnings card, and a live **NEW REQUEST** card with a
   30-second countdown (this is the customer's actual request).
2. **Send your price** — market-rate hint, one-tap price chips, bring-a-helper toggle, note to
   the customer.
3. **Waiting** — your bid is with the customer (there is a demo button to simulate their answer).
4. **The job** — start navigation → arrived → **condition check photos** (load protection) →
   driving → unload → payout screen with the 12% MOVO fee breakdown.

**The magic bit:** create a job as the customer, flip to *Driver*, send a price, flip back to
*Customer* — your bid appears in their quote list as "Your bid". If they pick you, your driver
screen jumps straight into the live job.

---

## Features beyond the brief

| Feature | Where |
|---|---|
| Demand-based pricing (surge) + market range | Request screen |
| Load-unit pricing model (items → tonnage) | `src/lib/geo.ts` |
| Vehicle sizing & capacity matching | Request screen |
| Condition-check photos (damage protection) | Driver job flow |
| Mover profiles: on-time %, damage-free %, reviews | Customer quote sheet |
| Driver verification + cargo insurance badges | Profile sheet, driver profile |
| Live demand countdown + radius widening | Offers / driver home |
| Eco (electric) vehicle option, zero-emission badge | Request screen |
| Tips, driver earnings chart, Friday payouts | Receipt / earnings tab |
| SOS + share-trip + insured-move messaging | Live trip |
| Custom animated vector map (no external tiles) | `src/components/MapCanvas.tsx` |

---

## Project layout

```
src/
  App.tsx                 shell: phone frame, role switcher, status bar
  store.tsx               shared app state + all live actions (submit/accept/bid/stage/rate)
  hooks/useAuth.tsx       Supabase session + profile (sign up, sign in, sign out)
  lib/
    supabase.ts           client + demo/live switch
    backend.ts            demo backend vs live backend (same interface) + realtime
    db.ts                 typed Supabase queries
    db.types.ts           row types
    types.ts              domain types
    data.ts               places, vehicles, items, extras, mock drivers
    geo.ts                distance + price estimation engine
    flow.ts               trip stage machine
  components/
    MapCanvas.tsx         hand-built vector city map + route + animated truck
    UI.tsx                buttons, chips, sheets, stars, avatars, vehicle glyphs
    BottomNav.tsx         tab bar
    PlacePicker.tsx       address picker sheet
  screens/
    AuthScreen.tsx        sign up / sign in (live mode only)
    CustomerApp.tsx  CustomerHome.tsx  CustomerRequest.tsx
    CustomerOffers.tsx  CustomerTracking.tsx  CustomerComplete.tsx
    DriverApp.tsx    DriverHome.tsx    DriverBid.tsx
    DriverWaiting.tsx  DriverJob.tsx

supabase/schema.sql       tables, RLS, realtime, storage bucket, seed drivers
vercel.json               SPA rewrites + asset caching
.github/workflows/ci.yml  type-check & build on every push
```

## Stack

React 19 · TypeScript · Vite · Tailwind CSS v4 · **Supabase** (Postgres + Auth + Realtime + Storage) ·
**Vercel** hosting · lucide-react icons.
No external assets — the map, icons and avatars are all generated in-app.

MVOEOF
mkdir -p "."
cat > "DEPLOY.md" <<'MVOEOF'
# MOVO — Go Live Guide (VS Code → GitHub → Supabase → Vercel)

Everything below is **free tier**. Total cost: **R0**. Time: about **45–60 minutes**.

You will end with:
- a **GitHub repo** holding the code
- a **Supabase project** with the database, auth and realtime
- a **live Vercel URL** (e.g. `movo-xyz.vercel.app`) that anyone can open
- two real browsers (customer + driver) doing a real live job against each other

---

## PART 0 — Get the three free accounts (10 min)

| # | Service | What for | Free tier |
|---|---------|----------|-----------|
| 1 | **GitHub** | store the code | unlimited public/private repos |
| 2 | **Supabase** | database + login + realtime | 500 MB DB, 1 GB storage, 5 GB bandwidth, 200 MAU |
| 3 | **Vercel** | host the website | unlimited deploys, 100 GB bandwidth |

Sign up with Google if you like — same account for all three is fine.

---

## PART 1 — Open the project in VS Code (5 min)

1. Download/copy the `movo` folder from this workspace to your computer (e.g. `C:\movo` or `~/movo`).
2. Open **VS Code** → `File` → `Open Folder…` → select the `movo` folder.
3. Open the terminal in VS Code: `` Ctrl + ` `` (Windows) / `` ⌃` `` (Mac).
4. Install the recommended extensions (click the Extensions icon → "Install All"):
   - **ESLint** → `dbaeumer.vscode-eslint`
   - **Prettier** → `esbenp.prettier-vscode`
   - **Supabase** (optional, for browsing your DB) → `Supabase.vscode-supabase`

### Run it right now (demo mode — no backend needed)

```bash
npm install
npm run dev
```

Open **http://localhost:5173** → the app boots in **demo mode** (fake drivers, fake quotes, works offline).
This proves your setup is good before you touch the cloud.

---

## PART 2 — Push it to GitHub (10 min)

**A. Create the repo**
1. Go to https://github.com/new
2. Owner: your account · Name: `movo` · Visibility: **Private** (or Public) · ☑ *Add a README* → **Create repository**

**B. Connect it from VS Code's terminal**

```bash
cd movo
git init
git add .
git commit -m "MOVO v1 — Uber-style mover marketplace"
git branch -M main
git remote add origin https://github.com/YOUR_USERNAME/movo.git
git push -u origin main
```

> If git asks for credentials: username = your GitHub username, password = a **Personal Access Token**
> (GitHub → Settings → Developer settings → Personal access tokens → *Generate* → tick `repo`).
> Or use the **GitHub CLI**: `gh auth login` then `gh repo create movo --private --source=. --push`.

> Your `.gitignore` already excludes `.env.local`, so your Supabase keys are never committed.

---

## PART 3 — Create the Supabase database (20 min)

1. Go to https://supabase.com → **New project**
   - Organisation: your name · Project name: `movo` · Database password: **invent one and save it** · Region: **Johannesburg (af-1)** if offered, else closest
   - Wait ~2 minutes while it provisions.

2. **Run the schema**
   - Open **SQL Editor** → **New query**
   - Open the file `supabase/schema.sql` from this project, copy **everything**, paste it in, press **Run**.
   - You should see no red errors. It creates 6 tables, RLS policies, realtime publication, a photo bucket and 5 seeded drivers.

3. **Turn on email login**
   - **Authentication → Providers → Email** → enable it.
   - (Optional) **Authentication → Sign In / Providers → Email → Confirm email**: turn **off** if you want instant sign-up without checking an inbox. Turn it **on** for production.

4. **Grab your keys**
   - **Project Settings → API** (or **Settings → API Keys** on the new UI)
   - Copy **Project URL** and the **anon / publishable** key.

---

## PART 4 — Connect the app to Supabase (5 min)

In the VS Code terminal at the project root:

```bash
cp .env.example .env.local
```

Open `.env.local` and paste your values:

```env
VITE_SUPABASE_URL=https://YOUR-PROJECT-REF.supabase.co
VITE_SUPABASE_ANON_KEY=eyJhbGciOi...your-anon-key...
```

Restart the dev server (`Ctrl+C` then `npm run dev`).

**Now the app is live-mode:** you get a sign-up screen, accounts are stored in Supabase, quotes/trips sync in realtime.
> `VITE_` variables are public by design — the *anon* key is safe in the browser. Never put the `service_role` key in the frontend.

---

## PART 5 — Deploy to Vercel (10 min)

1. Go to https://vercel.com → **Add New… → Project** → **Import** the `movo` repo.
2. Framework preset: **Vite** (auto-detected) · Build command: `npm run build` · Output: `dist` → **Deploy**.
3. Add the environment variables (vercel dashboard → your project → **Settings → Environment Variables**):
   - `VITE_SUPABASE_URL` → your project URL
   - `VITE_SUPABASE_ANON_KEY` → your anon key
   - Tick **Production**, **Preview** and **Development**, then **Save** and redeploy.
4. Deploy again (**Deployments → ⋯ → Redeploy**) so the env vars take effect.

**You now have a live URL** 🎉 — e.g. `https://movo.vercel.app`

5. Tell Supabase about it: **Authentication → URL Configuration → Site URL** = `https://movo.vercel.app`
   and add it under **Redirect URLs**.

---

## PART 6 — Test the real marketplace (10 min)

1. Open the live URL in **Chrome** (customer) and **Incognito / another browser** (driver) — or use a phone on mobile data for the driver.
2. **Customer tab** → Sign up (choose *I want to move*) → Get mover quotes → *Get quotes*.
3. **Driver tab** → Sign up (choose *Drive & earn*) → you get a **NEW REQUEST** card instantly (realtime) → **Send price** → e.g. R480.
4. Back in the **customer** tab: the driver's quote appears in the list with **"Your bid"** — no refresh needed.
5. Customer taps **Select** → the driver tab flips straight to **New job accepted** with the pickup/drop-off.
6. Driver taps **Start navigation → I've arrived → Load & secure items → confirm → Let's drive → Arrived → Unload complete**.
7. The customer sees the trip timeline advance live and lands on the receipt → rate + tip.
8. Check **Supabase → Table Editor → jobs / quotes / job_events / reviews** — your data is really there.

---

## PART 7 — Production checklist

- [ ] **Custom domain** — Vercel → Settings → Domains → add `yourdomain.co.za`
- [ ] **Email confirmation ON** in Supabase for real sign-ups
- [ ] **Password reset / Google login** — Supabase → Authentication → Providers
- [ ] **Rate limits** — Supabase → Authentication → Rate Limits (protects you from abuse on the free tier)
- [ ] **Storage bucket limits** — bucket `job-photos` is public for now; make it private + signed URLs for production
- [ ] **Monitoring** — Vercel Analytics (free) + Supabase logs
- [ ] **Backups** — Supabase → Database → Backups (free tier: 7 days)

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| "Sign in to request a mover" toast | You are in demo mode — `.env.local` is missing or the dev server wasn't restarted |
| Sign-up works but no profile | Run `supabase/schema.sql` again (it is idempotent) |
| Driver never sees the new request | Realtime not enabled → run the SQL, then confirm **quotes/jobs/job_events/messages** are in `supabase_realtime` (Dashboard → Database → Replication) |
| "duplicate key value violates unique constraint quotes_job_id_driver_id" | Driver bid twice — the code upserts, so just refresh |
| Vercel shows a blank page | Env vars missing → add them and **Redeploy** (not just restart) |
| CORS error | Supabase → Settings → API → add your Vercel URL to **Allowed Origins** |
| 404 on refresh | `vercel.json` rewrites handle this — make sure it deployed |

---

## What's next (production roadmap)

1. **Real GPS** — driver app posts `lat/lng` every 10 s to a `driver_locations` table; customer map follows it
2. **Push notifications** — Supabase Edge Function + FCM/APNs for "new job near you"
3. **Payments** — Yoco/PayFast/Stripe checkout + `payment_intent` on the job
4. **In-app chat** — the `messages` table and realtime channel are already wired; build the bubbles UI
5. **Native apps** — wrap the same Vite build with Capacitor for Android/iOS
6. **Fare rules** — move the pricing engine from `src/lib/geo.ts` into a Postgres function so the server is the source of truth

---

## Command cheat-sheet

```bash
npm install          # install deps
npm run dev          # local dev server (demo mode without .env.local)
npm run build        # production build → dist/
npm run preview      # preview the production build locally
git add . && git commit -m "wip"
git push             # pushes to GitHub → Vercel auto-deploys
```

MVOEOF
mkdir -p "."
cat > "FROM_SCRATCH.md" <<'MVOEOF'
# MOVO — Build It From Scratch (VS Code)

Every file, in the order you should create it, with **what goes where** and **why**.
Two ways to use this guide:

- **Path A — 60 seconds (recommended):** paste `bootstrap-movo.sh` into the VS Code terminal. It writes all 41 files for you, installs the deps and builds.
- **Path B — learn it:** create each file yourself in the order below. Each entry says the exact path to create, what to paste, and what it does.

---

## PATH A — the 60-second build

**1.** Open VS Code → `File ▸ Open Folder…` → pick an empty parent folder (e.g. `~/`).

**2.** Open the terminal (`` Ctrl + ` `` / `` ⌃` ``) and create the builder file:

```bash
curl -o bootstrap-movo.sh https://YOUR-LINK/bootstrap-movo.sh   # or paste the file you downloaded
```

**3.** Run it:

```bash
bash bootstrap-movo.sh
```

> **Windows users:** don't use PowerShell for this one. Right-click inside the folder →
> **Open in Git Bash** (install Git for Windows if needed), or use WSL. Then run
> `bash bootstrap-movo.sh`. Everything after this works fine in PowerShell too.

It prints exactly what it does and ends with:

```
  MOVO is ready.
  Start it:      cd ~/movo && npm run dev
  Then open:     http://localhost:5173
```

**4.** Start it:

```bash
cd ~/movo
npm run dev
```

🎉 You now have the whole MOVO app running in **demo mode** (no backend needed yet).
Then continue with **PART 2 → 5** below to connect Supabase, GitHub and Vercel.

---

## PATH B — create every file yourself

### STEP 1 — Project skeleton

**Terminal (in VS Code):**

```bash
npm create vite@latest movo -- --template react-ts
cd movo
npm install
npm i @supabase/supabase-js lucide-react
npm i -D tailwindcss @tailwindcss/vite
```

Then delete the template files you won't use:

```bash
rm src/App.css src/assets/react.svg
```

**`vite.config.ts`** — *replace the whole file* (adds React + Tailwind plugins, opens the dev server on all interfaces so Vercel & your phone can reach it):

```ts
import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'

export default defineConfig({
  plugins: [react(), tailwindcss()],
  server: {
    host: '0.0.0.0',
    port: 5173,
    allowedHosts: true,
  },
})
```

**`index.html`** — *replace the whole file* (sets the app title + mobile viewport):

```html
<!doctype html>
<html lang="en">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
    <meta name="theme-color" content="#0B5FD6" />
    <title>MOVO — Move anything, like Uber</title>
  </head>
  <body>
    <div id="root"></div>
    <script type="module" src="/src/main.tsx"></script>
  </body>
</html>
```

**`src/index.css`** — *replace the whole file*. This is the **blue & white theme**: all brand colours, the phone-frame styles and every animation.

```css
@import "tailwindcss";

@theme {
  --font-sans: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue",
    "Noto Sans", Arial, sans-serif;

  --color-brand-50: #eff5ff;
  --color-brand-100: #dbe9ff;
  --color-brand-200: #bfd7ff;
  --color-brand-300: #93bbff;
  --color-brand-400: #5f98ff;
  --color-brand-500: #3479ff;
  --color-brand-600: #0b5fd6;
  --color-brand-700: #0a4ca8;
  --color-brand-800: #0d3f84;
  --color-brand-900: #10356b;
  --color-brand-950: #081f41;

  --color-ink: #0b1524;
  --color-ink-2: #1b2a3d;
  --color-muted: #64748b;
  --color-line: #e6edf6;

  --color-mint: #00c2a8;
  --color-amber: #ffb020;
  --color-coral: #f2506e;
}

@layer base {
  * { -webkit-tap-highlight-color: transparent; }
  html, body, #root { height: 100%; }
  body {
    margin: 0;
    background: #eaf0fa;
    color: var(--color-ink);
    font-family: var(--font-sans);
    -webkit-font-smoothing: antialiased;
    overscroll-behavior: none;
  }
  button { font-family: inherit; }
  input, select, textarea { font-family: inherit; }
  ::-webkit-scrollbar { width: 0; height: 0; }
}

@layer components {
  .card {
    border-radius: 1.25rem;
    background: #fff;
    box-shadow: 0 1px 2px rgba(8,31,65,.04), 0 8px 24px -12px rgba(8,31,65,.18);
  }
  .card-soft { border-radius: 1.25rem; background: #fff; border: 1px solid var(--color-line); }
  .hairline { border-bottom: 1px solid var(--color-line); }
  .press { transition: transform .12s ease, opacity .12s ease; }
  .press:active { transform: scale(.97); opacity: .92; }
  .btn-primary {
    background-image: linear-gradient(135deg, #3479ff 0%, #0b5fd6 55%, #0a4ca8 100%);
    color: #fff;
    box-shadow: 0 10px 22px -10px rgba(11,95,214,.75);
  }
  .btn-dark { background: #0b1524; color: #fff; }
  .input-field {
    width: 100%; border-radius: .875rem; border: 1px solid var(--color-line);
    background: #f6f9fe; padding: .75rem .875rem; font-size: .9375rem;
    color: var(--color-ink); outline: none;
  }
  .input-field:focus {
    border-color: var(--color-brand-400); background: #fff;
    box-shadow: 0 0 0 3px rgba(52,121,255,.12);
  }
  .sheet-shadow { box-shadow: 0 -12px 40px -12px rgba(8,31,65,.35); }
  .scroll-x { display: flex; gap: .625rem; overflow-x: auto; scrollbar-width: none; }
  .no-scrollbar::-webkit-scrollbar { display: none; }
}

@layer utilities {
  .tnum { font-variant-numeric: tabular-nums; }
  .safe-b { padding-bottom: env(safe-area-inset-bottom, 0px); }
}

@media (max-width: 640px) {
  .phone-shell { padding: 0 !important; }
  .phone-screen { border-radius: 0 !important; }
}

@keyframes pulse-ring {
  0%   { transform: scale(.6); opacity: .55; }
  70%  { transform: scale(2.1); opacity: 0; }
  100% { transform: scale(2.1); opacity: 0; }
}
.animate-pulse-ring { animation: pulse-ring 2s cubic-bezier(.22,.61,.36,1) infinite; transform-origin: center; }

@keyframes slide-up {
  from { transform: translateY(14px); opacity: 0; }
  to   { transform: translateY(0); opacity: 1; }
}
.animate-slide-up { animation: slide-up .32s cubic-bezier(.22,.61,.36,1) both; }

@keyframes pop-in {
  0%   { transform: scale(.85); opacity: 0; }
  60%  { transform: scale(1.03); }
  100% { transform: scale(1); opacity: 1; }
}
.animate-pop-in { animation: pop-in .34s cubic-bezier(.22,.61,.36,1) both; }

@keyframes dash { to { stroke-dashoffset: -40; } }
.animate-dash { animation: dash 1.1s linear infinite; }

@keyframes toast-in {
  from { transform: translate(-50%, 24px); opacity: 0; }
  to   { transform: translate(-50%, 0); opacity: 1; }
}
.animate-toast-in { animation: toast-in .28s cubic-bezier(.22,.61,.36,1) both; }

@keyframes shimmer { 100% { transform: translateX(100%); } }
.shimmer { position: relative; overflow: hidden; }
.shimmer::after {
  content: ""; position: absolute; inset: 0; transform: translateX(-100%);
  background: linear-gradient(90deg, rgba(255,255,255,0) 0%, rgba(255,255,255,.55) 50%, rgba(255,255,255,0) 100%);
  animation: shimmer 1.4s infinite;
}
```

> The full theme file (with every keyframe) is in `src/index.css` of this project — copy it wholesale if you prefer.

**`src/main.tsx`** — *replace the whole file* (mounts React, loads the theme):

```tsx
import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import './index.css'
import App from './App.tsx'

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <App />
  </StrictMode>,
)
```

**`src/vite-env.d.ts`** — *replace* (adds the Supabase env variables to TypeScript):

```ts
/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_SUPABASE_URL?: string
  readonly VITE_SUPABASE_ANON_KEY?: string
  readonly VITE_DEMO_MODE?: string
}

interface ImportMeta {
  readonly env: ImportMetaEnv
}
```

---

### STEP 2 — The data layer (`src/lib/`)

Create these files in order. They are pure TypeScript — no UI.

| # | File | Paste | What it does |
|---|------|-------|--------------|
| 1 | `src/lib/types.ts` | from this project | Every type: `Place`, `VehicleDef`, `ItemDef`, `JobRequest`, `Quote`, `TripStage`, `BidRequest` |
| 2 | `src/lib/db.types.ts` | from this project | The Supabase **row** types (snake_case) |
| 3 | `src/lib/data.ts` | from this project | All content: 12 Durban places, 5 vehicles, 12 item types, 6 extras, mock drivers, earnings history |
| 4 | `src/lib/geo.ts` | from this project | **The pricing engine** — distance + load units + vehicle rate + demand surge → `estimate()` |
| 5 | `src/lib/flow.ts` | from this project | The trip stage machine (`accepted → enroute → arrived → loading → onway → arrivedDest → complete`) |
| 6 | `src/lib/supabase.ts` | below | Creates the Supabase client + the demo/live switch |

**`src/lib/supabase.ts`** — *paste this whole file*:

```ts
import { createClient } from '@supabase/supabase-js'

const url = (import.meta.env.VITE_SUPABASE_URL ?? '').trim()
const anonKey = (import.meta.env.VITE_SUPABASE_ANON_KEY ?? '').trim()

/** True when real Supabase credentials are present in .env.local */
export const isSupabaseConfigured = url.length > 0 && anonKey.length > 0

/** Set VITE_DEMO_MODE=true to run fully offline with fake data. */
export const isDemoMode = import.meta.env.VITE_DEMO_MODE === 'true' || !isSupabaseConfigured

export const supabase = createClient(
  url || 'https://demo.supabase.co',
  anonKey || 'demo-anon-key',
  {
    auth: {
      persistSession: true,
      autoRefreshToken: true,
      detectSessionInUrl: true,
      flowType: 'implicit',
    },
  },
)
```

---

### STEP 3 — The backend (`src/lib/db.ts` + `src/lib/backend.ts`)

| # | File | Paste | What it does |
|---|------|-------|--------------|
| 7 | `src/lib/db.ts` | from this project | Typed Supabase queries: `createJob`, `listQuotes`, `sendQuote`, `acceptQuote`, `setJobStage`, `rateJob`, `listOpenJobs`, `listMessages`, `sendMessage`, `uploadJobPhoto` |
| 8 | `src/lib/backend.ts` | from this project | **One interface, two implementations** — a fake demo backend and the real Supabase backend, plus the realtime subscriptions (`subscribeQuotes`, `subscribeJob`, `subscribeOpenJobs`, `subscribeMessages`) |

---

### STEP 4 — Shared state & auth

| # | File | Paste | What it does |
|---|------|-------|--------------|
| 9 | `src/store.tsx` | from this project | The app's brain. Holds the request, quotes, trip stage, driver profile — **and** all the live actions: `submitRequest()`, `acceptQuote()`, `sendBid()`, `advanceStage()`, `rateDriver()`, `refreshOpenJobs()` |
| 10 | `src/hooks/useAuth.tsx` | from this project | Supabase session: sign up, sign in, sign out, keeps your profile in sync, `setOnline()` |

---

### STEP 5 — Reusable UI (`src/components/`)

| # | File | Paste | What it does |
|---|------|-------|--------------|
| 11 | `src/components/UI.tsx` | from this project | Buttons, chips, sheets (bottom modals), stars, avatars, badges, steppers, segmented controls, and the hand-drawn **vehicle glyphs** |
| 12 | `src/components/MapCanvas.tsx` | from this project | The **entire map**: hand-built vector city (streets, blocks, river, ocean, suburb labels), the blue route, the animated truck, pickup/drop-off markers |
| 13 | `src/components/BottomNav.tsx` | from this project | The tab bar at the bottom |
| 14 | `src/components/PlacePicker.tsx` | from this project | Search + pick a suburb/address |

---

### STEP 6 — Screens (`src/screens/`)

Build the customer side first, then the driver side.

| # | File | Paste | Screen |
|---|------|-------|--------|
| 15 | `src/screens/CustomerApp.tsx` | from this project | Router for the customer side |
| 16 | `src/screens/CustomerHome.tsx` | from this project | Home + **Activity** + **Messages** + **Account** tabs |
| 17 | `src/screens/CustomerRequest.tsx` | from this project | Book a mover (items, vehicle, extras, budget slider) |
| 18 | `src/screens/CustomerOffers.tsx` | from this project | Compare & choose (quotes arrive live) + mover profile sheet |
| 19 | `src/screens/CustomerTracking.tsx` | from this project | The live trip (map, progress bar, timeline, SOS) |
| 20 | `src/screens/CustomerComplete.tsx` | from this project | Rating, tip, receipt |
| 21 | `src/screens/DriverApp.tsx` | from this project | Router for the driver side + live open-job sync |
| 22 | `src/screens/DriverHome.tsx` | from this project | Requests feed, online toggle, earnings chart + Earnings/Profile tabs |
| 23 | `src/screens/DriverBid.tsx` | from this project | Send your price (market hint, quick chips, helper toggle) |
| 24 | `src/screens/DriverWaiting.tsx` | from this project | Waiting for the customer |
| 25 | `src/screens/DriverJob.tsx` | from this project | The job: navigate → arrived → **condition photos** → drive → unload → payout |
| 26 | `src/screens/AuthScreen.tsx` | from this project | Sign up / sign in (only shown in live mode) |

**`src/App.tsx`** — *replace the whole file*. This is the shell: the phone frame, the Customer/Driver switch and the auth gate.

```tsx
import { useEffect, useState } from 'react'
import { BatteryMedium, Signal, Wifi } from 'lucide-react'
import { StoreProvider, useStore } from './store'
import { AuthProvider, useAuth } from './hooks/useAuth'
import { CustomerApp } from './screens/CustomerApp'
import { DriverApp } from './screens/DriverApp'
import { AuthScreen } from './screens/AuthScreen'
import { Toast } from './components/UI'
import { isLive } from './lib/backend'

function StatusBar() {
  const [time, setTime] = useState(() =>
    new Date().toLocaleTimeString('en-ZA', { hour: '2-digit', minute: '2-digit', hour12: false }),
  )
  useEffect(() => {
    const t = setInterval(
      () =>
        setTime(
          new Date().toLocaleTimeString('en-ZA', {
            hour: '2-digit', minute: '2-digit', hour12: false,
          }),
        ),
      20000,
    )
    return () => clearInterval(t)
  }, [])
  return (
    <div className="flex h-9 shrink-0 items-center justify-between px-6 text-[12.5px] font-semibold text-ink">
      <span className="tnum">{time}</span>
      <span className="flex items-center gap-1.5 opacity-90">
        <Signal size={13} strokeWidth={2.6} />
        <Wifi size={13} strokeWidth={2.6} />
        <BatteryMedium size={15} strokeWidth={2.2} />
      </span>
    </div>
  )
}
```

> The rest of `App.tsx` (the RoleToggle + phone frame) is in this project — copy it wholesale.

---

### STEP 7 — Supabase files

**`supabase/schema.sql`** — create the folder `supabase/` and paste the file from this project.
It contains: tables, indexes, the auto-profile trigger, `accept_quote()`, `set_job_stage()`, `rate_job()`, RLS policies, realtime publication, storage bucket and seeded drivers.

---

### STEP 8 — Deploy files

| File | Paste | Why |
|------|-------|-----|
| `.env.example` | from this project | Template for your keys |
| `.gitignore` | from this project | **Blocks `.env.local` from being committed** — critical |
| `vercel.json` | from this project | SPA rewrites + long-lived asset caching |
| `.github/workflows/ci.yml` | from this project | Builds on every push (free GitHub Actions) |

---

## PART 2 — Supabase (the database)

1. https://supabase.com → **New project** → name `movo` → region **Johannesburg (af-1)** → save the DB password.
2. **SQL Editor → New query** → open `supabase/schema.sql` → **copy everything** → paste → **Run**.
3. **Authentication → Providers → Email** → enable.
4. **Project Settings → API** → copy **Project URL** + **anon key**.

## PART 3 — Environment file

Create **`.env.local`** in the project root (same level as `package.json`):

```env
VITE_SUPABASE_URL=https://YOUR-PROJECT-REF.supabase.co
VITE_SUPABASE_ANON_KEY=eyJhbGciOi...your-anon-key...
```

Restart `npm run dev`. The app now shows the **sign-up screen** and talks to your database.

## PART 4 — GitHub

```bash
cd movo
git init
git add .
git commit -m "MOVO v1"
git branch -M main
git remote add origin https://github.com/YOUR_USERNAME/movo.git
git push -u origin main
```

## PART 5 — Vercel

1. https://vercel.com → **Add New → Project → Import** `movo`.
2. Framework **Vite** · Build `npm run build` · Output `dist` → **Deploy**.
3. **Settings → Environment Variables** → add `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` → **Deploy** again.
4. Supabase → **Authentication → URL Configuration → Site URL** = your Vercel URL (+ add it to Redirect URLs).

---

## Where each file lives — quick map

```
movo/
├─ .env.local              ← YOUR KEYS (never commit)
├─ .env.example            ← template
├─ .gitignore              ← keeps .env.local out of git
├─ vercel.json             ← Vercel SPA config
├─ index.html
├─ package.json
├─ vite.config.ts
├─ tsconfig*.json
├─ supabase/
│  └─ schema.sql           ← paste into Supabase SQL Editor
├─ .github/workflows/ci.yml
└─ src/
   ├─ main.tsx             ← entry
   ├─ index.css            ← blue & white theme + animations
   ├─ App.tsx              ← phone frame + role switch + auth gate
   ├─ vite-env.d.ts
   ├─ store.tsx            ← app state + live actions
   ├─ hooks/useAuth.tsx
   ├─ lib/                 ← types, data, geo, flow, supabase, db, backend
   ├─ components/          ← UI, MapCanvas, BottomNav, PlacePicker
   └─ screens/             ← Customer* and Driver* screens
```

## Debugging cheat-sheet

| Problem | Fix |
|---|---|
| `npm run dev` says "command not found" | you skipped `npm install` |
| Blank white page | open the browser console — usually a typo in a pasted file; `npm run build` shows the exact file + line |
| Tailwind classes do nothing | `@import "tailwindcss";` missing in `index.css`, or the `@tailwindcss/vite` plugin missing from `vite.config.ts` |
| "Sign in to request a mover" | no `.env.local` → you're in demo mode (that is fine) |
| Sign-up fails | email provider not enabled in Supabase → Authentication → Providers |
| Driver never sees the job | realtime not enabled → re-run `supabase/schema.sql` |
| Vercel blank page | env vars not added → add them and **Redeploy** |

MVOEOF

step "[2/5]" "Installing dependencies (npm install, 1-3 min)..."
npm install --no-audit --no-fund >/dev/null 2>&1 || npm install
step "      $(node -e "const p=require('./package.json');console.log(Object.keys(p.dependencies).join(', '))")"

step "[3/5]" "Creating .env.local (empty for now - you fill this in later)"
cat > .env.local <<'ENVEOF'
# Paste your Supabase keys here (Supabase Dashboard -> Project Settings -> API).
# Leave these blank to run the app in offline demo mode.
VITE_SUPABASE_URL=
VITE_SUPABASE_ANON_KEY=
ENVEOF

step "[4/5]" "Type-checking and building..."
npm run build >/dev/null 2>&1 || { npm run build; fail "Build failed - see the error above."; }

step "[5/5]" "Done."

echo ""
echo "  ${BOLD}What was created:${NC}"
find . -type f \
  -not -path './node_modules/*' \
  -not -path './dist/*' \
  -not -name '.env.local' \
  | sort | sed 's|^\./||' | awk '{printf "    %s\n", $0}' | head -60

echo ""
echo "  ============================================================"
echo "   ${GREEN}MOVO is ready.${NC}"
echo ""
echo "   ${BOLD}Start it:${NC}"
echo "     cd \"$TARGET_DIR\""
echo "     npm run dev"
echo ""
echo "   ${BOLD}Then open:${NC}  http://localhost:5173"
echo ""
echo "   ${BOLD}Next (see DEPLOY.md for the full walkthrough):${NC}"
echo "     1. Supabase  -> paste supabase/schema.sql in the SQL Editor"
echo "     2. .env.local -> add your Project URL + anon key"
echo "     3. GitHub    -> git init && git add . && git commit && git push"
echo "     4. Vercel    -> import the repo, add 2 env vars, deploy"
echo "  ============================================================"
echo ""
