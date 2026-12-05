import { createContext, useContext, useMemo, useState, type ReactNode } from 'react'

interface CartDrawer {
  isOpen: boolean
  open: () => void
  close: () => void
}

const CartDrawerContext = createContext<CartDrawer | null>(null)

export function CartDrawerProvider({ children }: { children: ReactNode }) {
  const [isOpen, setIsOpen] = useState(false)
  const value = useMemo(
    () => ({
      isOpen,
      open: () => {
        setIsOpen(true)
      },
      close: () => {
        setIsOpen(false)
      },
    }),
    [isOpen],
  )
  return <CartDrawerContext value={value}>{children}</CartDrawerContext>
}

// eslint-disable-next-line react-refresh/only-export-components -- the hook belongs with its provider
export function useCartDrawer(): CartDrawer {
  const drawer = useContext(CartDrawerContext)
  if (!drawer) throw new Error('useCartDrawer must be used inside CartDrawerProvider')
  return drawer
}
