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
