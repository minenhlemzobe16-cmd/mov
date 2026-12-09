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
