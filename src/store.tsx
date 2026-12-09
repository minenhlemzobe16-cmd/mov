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
