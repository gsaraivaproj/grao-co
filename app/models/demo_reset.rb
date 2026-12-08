# The public demo's daily clean-up, and the record of each run. It puts every
# catalog bag back on the shelf and removes what visitors left behind a day
# ago: finished orders, their reservations and Stripe events, and carts whose
# cookie has expired.
#
# It only ever touches this database. Nothing here calls Stripe: an old
# order's PaymentIntent was paid, refunded or cancelled before its order
# finished, and stays in Stripe's test dashboard. A webhook that arrives
# later for a removed order is acknowledged as `unknown_order` (ADR-0003).
#
# Anything a buyer may still be in the middle of is left alone: an order whose
# reservation is still active (waiting for the card, a declined card being
# retried, a payment Stripe has not confirmed yet) is never removed, and the
# stock it holds stays held.
class DemoReset < ApplicationRecord
  INTERVAL = 1.day
  # Orders, reservations and events younger than this stay, so a buyer's
  # order page keeps working for a day.
  KEEP = 1.day
  # The cart cookie is set once, when the cart is created, for this long.
  CART_LIFETIME = CurrentCart::LIFETIME

  validates :ran_at, presence: true

  def self.due?(now = Time.current)
    last = maximum(:ran_at)
    last.nil? || last <= now - INTERVAL
  end

  # Runs the reset if a day has passed since the last one and returns its
  # record, or nil. Callers may race (two job runs, a manual run): the
  # transaction-scoped advisory lock lets one through and the others then see
  # it is no longer due. A transaction-scoped lock, unlike a session lock,
  # is safe behind Neon's PgBouncer in transaction mode.
  def self.run_if_due(now: Time.current)
    transaction do
      connection.execute("SELECT pg_advisory_xact_lock(hashtext('demo_reset'))")
      run!(now:) if due?(now)
    end
  end

  def self.run!(now: Time.current)
    transaction do
      counts = remove_old_records(now - KEEP).merge(remove_expired_carts(now - CART_LIFETIME))
      counts[:variants_restocked] = restock
      create!(ran_at: now, counts:)
    end
  end

  # Each variant goes back to its catalog stock, less what active reservations
  # still hold, so that releasing them later brings it to exactly the catalog
  # stock. One UPDATE, so the stock and the reservations are read together.
  def self.restock
    stock = CatalogSeed.new.starting_stock
    return 0 if stock.empty?

    catalog = stock.map { |sku, quantity| sanitize_sql_array([ "(?, ?)", sku, quantity ]) }.join(", ")
    connection.update(sanitize_sql_array([ <<~SQL.squish, Time.current ]), "Demo restock")
      UPDATE variants
      SET updated_at = ?, stock = GREATEST(catalog.stock - COALESCE((
        SELECT SUM(reservation_items.quantity)
        FROM reservation_items
        JOIN reservations ON reservations.id = reservation_items.reservation_id
        WHERE reservation_items.variant_id = variants.id
          AND reservations.released_at IS NULL AND reservations.committed_at IS NULL
      ), 0), 0)
      FROM (VALUES #{catalog}) AS catalog(sku, stock)
      WHERE variants.sku = catalog.sku
    SQL
  end

  # Orders whose reservation ended (paid, expired, cancelled) before the
  # cutoff, then any other ended reservation, then processed Stripe events.
  def self.remove_old_records(cutoff)
    ended = Reservation.where.not(released_at: nil).or(Reservation.where.not(committed_at: nil))
    old = ended.where(created_at: ...cutoff)

    orders = Order.where(reservation_id: old.select(:id)).delete_all # their lines go too (ON DELETE CASCADE)
    reservations = old.where.missing(:order).delete_all
    events = StripeEvent.where.not(processed_at: nil).where(created_at: ...cutoff).delete_all
    { orders_removed: orders, reservations_removed: reservations, stripe_events_removed: events }
  end

  # Nobody can reach these carts any more: the cookie lasts CART_LIFETIME
  # from the cart's creation. An order keeps its own lines (cart_id is
  # nullified).
  def self.remove_expired_carts(cutoff)
    { carts_removed: Cart.where(created_at: ...cutoff).delete_all }
  end
  private_class_method :restock, :remove_old_records, :remove_expired_carts
end
