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
