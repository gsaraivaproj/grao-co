# Applies one Stripe event to its order and says what happened (an outcome
# from StripeEvent::OUTCOMES). Webhooks are the source of truth for payment:
# nothing here calls Stripe back.
#
# Events can arrive in any order and more than once. Every status change goes
# through Order#transition_to!, which only moves forward, so a late or
# repeated event simply finds the order already past it ("stale") and changes
# nothing. Details that do not move the status (the card's brand and last
# four) are written whatever the order's status.
class StripeEventHandler
  HANDLERS = {
    "payment_intent.succeeded" => :succeeded,
    "payment_intent.payment_failed" => :payment_failed,
    "payment_intent.canceled" => :canceled,
    "charge.succeeded" => :charge_succeeded,
    "charge.refunded" => :charge_refunded
  }.freeze

  def self.call(event)
    new(event).call
  end

  def initialize(event)
    @event = event
    @facts = event.facts
    @now = Time.current
  end

  def call
    handler = HANDLERS[@event.event_type]
    return "ignored" unless handler

    order = @event.payment_intent_id && Order.find_by(stripe_payment_intent_id: @event.payment_intent_id)
    unless order
      # Acknowledged, not retried: another environment's PaymentIntent on a
      # shared Stripe account, or a test event. Retrying would never find it.
      Rails.logger.warn("Stripe event #{@event.stripe_id} (#{@event.event_type}) is for no known order " \
                        "(PaymentIntent #{@event.payment_intent_id.inspect}); acknowledged and dropped")
      return "unknown_order"
    end

    send(handler, order) ? "applied" : "stale"
  end

  private

  def succeeded(order)
    return true if mark_paid(order)

    # The sweep cancels a PaymentIntent before expiring its order, so a
    # payment can't succeed after that. If it ever does, say so loudly.
    if order.status.in?(%w[expired canceled])
      Rails.logger.error("Order #{order.id} is #{order.status} but its payment succeeded: refund it by hand")
    end
    false
  end

  def payment_failed(order)
    order.transition_to!("failed", failure_message: @facts["failure_message"], **card(order))
  end

  def canceled(order)
    moved = order.transition_to!("canceled")
    order.reservation.release!(now: @now) if moved
    moved
  end

  def charge_succeeded(order)
    record_card(order)
  end

  # A full refund ends the order. If it arrives before payment_intent.succeeded
  # (Stripe does not promise an order), the payment clearly went through, so
  # the order is marked paid first; the late succeeded event is then stale.
  def charge_refunded(order)
    record_card(order)
    unless @facts["refunded"]
      Rails.logger.info("Order #{order.id}: partial refund of #{@facts["amount_refunded"]} cents, status unchanged")
      return false
    end

    mark_paid(order)
    order.transition_to!("refunded", refunded_at: @now)
  end

  # Paid: the stock is sold for good and the cart it came from is emptied.
  def mark_paid(order)
    return false unless order.transition_to!("paid", paid_at: @now, failure_message: nil, **card(order))

    order.reservation.commit!(now: @now)
    order.cart&.items&.delete_all
    true
  end

  def record_card(order)
    details = card(order)
    details.any? && Order.where(id: order.id).update_all(details.merge(updated_at: @now)) == 1
  end

  # Brand and last four from this event, falling back to what the order has.
  def card(order)
    {
      payment_method_brand: @facts["card_brand"] || order.payment_method_brand,
      payment_method_last4: @facts["card_last4"] || order.payment_method_last4
    }.compact
  end
end
