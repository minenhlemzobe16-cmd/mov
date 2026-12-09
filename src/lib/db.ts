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
