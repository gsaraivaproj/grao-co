import { useQuery, useQueryClient } from '@tanstack/react-query'
import { useEffect, useState } from 'react'
import { fetchOrder, isAwaitingPayment } from '../api/orders'
import { CART_KEY } from '../cart/useCart'

export const POLL_INTERVAL_MS = 2_000
export const POLL_TIMEOUT_MS = 60_000

/**
 * The order, re-read every couple of seconds while its payment is still
 * unconfirmed: the browser knows Stripe accepted the card, but only Stripe's
 * webhook marks the order paid. Polling stops when the status settles or after
 * POLL_TIMEOUT_MS; `checkAgain` starts another round.
 */
export function useOrderStatus(token: string) {
  const queryClient = useQueryClient()
  const [round, setRound] = useState(0)
  const [timedOut, setTimedOut] = useState(false)

  const query = useQuery({
    queryKey: ['order', token],
    queryFn: ({ signal }) => fetchOrder(token, signal),
    staleTime: 0,
    refetchInterval: (current) => {
      const status = current.state.data?.status
      return status && isAwaitingPayment(status) && !timedOut ? POLL_INTERVAL_MS : false
    },
  })
  const status = query.data?.status
  const waiting = status !== undefined && isAwaitingPayment(status)

  useEffect(() => {
    if (!waiting) return
    const timer = setTimeout(() => {
      setTimedOut(true)
    }, POLL_TIMEOUT_MS)
    return () => {
      clearTimeout(timer)
    }
  }, [waiting, round])

  // The server empties the cart once the order is paid; show that at once.
  useEffect(() => {
    if (status === 'paid') void queryClient.invalidateQueries({ queryKey: CART_KEY })
  }, [status, queryClient])

  return {
    query,
    waiting,
    timedOut: waiting && timedOut,
    checkAgain: () => {
      setTimedOut(false)
      setRound((value) => value + 1)
      void query.refetch()
    },
  }
}
