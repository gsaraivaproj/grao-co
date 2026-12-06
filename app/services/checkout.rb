# Turns the visitor's cart into an order waiting for payment:
#
# 1. price every line on the server, from the variants, and freeze the total;
# 2. take the stock (Reservation.take!), all or nothing, in the same
#    transaction that saves the order;
# 3. outside that transaction (no database locks held while calling Stripe),
#    create the PaymentIntent for the frozen total.
#
# If Stripe fails, the order is cancelled and its stock goes back at once.
class Checkout
  class EmptyCart < StandardError; end

  Result = Data.define(:order, :client_secret)

  def initialize(cart:, contact:)
    @cart = cart
    @contact = contact
  end

  def call
    raise PaymentGateway::NotConfigured, "STRIPE_SECRET_KEY is not set" unless PaymentGateway.configured?
    raise EmptyCart, "Your cart is empty" if @cart.nil? || @cart.items.empty?

    order = place_order
    begin
      intent = PaymentGateway.create_payment_intent(order)
    rescue PaymentGateway::Unavailable
      Order.transaction { order.transition_to!("canceled") && order.reservation.release! }
      raise
    end
    order.transition_to!("awaiting_payment", stripe_payment_intent_id: intent.id)
    Result.new(order:, client_secret: intent.client_secret)
  end

  private

  # Raises ActiveRecord::RecordInvalid for bad contact details and
  # Reservation::InsufficientStock for a line that ran out; either way the
  # transaction rolls back and no stock is held.
  def place_order
    Order.transaction do
      order = Order.from_cart(@cart, **@contact)
      quantities = order.items.to_h { |item| [ item.variant_id, item.quantity ] }
      order.reservation = Reservation.take!(quantities)
      order.save!
      order
    end
  end
end
