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
