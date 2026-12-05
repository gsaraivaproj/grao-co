# A checkout that became an order. Its lines, prices and total are frozen at
# checkout; its status only moves along TRANSITIONS, and every move is one
# conditional UPDATE, so two processes (the webhook job and the expiry sweep,
# say) can never both move the same order.
class Order < ApplicationRecord
  class InvalidTransition < StandardError; end

  STATUSES = %w[pending awaiting_payment paid failed expired canceled refunded].freeze

  # Where each status may go next. "failed" is not final: the buyer can try
  # another card on the same PaymentIntent until the reservation expires.
  TRANSITIONS = {
    "pending" => %w[awaiting_payment canceled expired],
    "awaiting_payment" => %w[paid failed canceled expired],
    "failed" => %w[paid failed canceled expired],
    "paid" => %w[refunded]
  }.freeze

  CURRENCY = "eur".freeze
  SHIPPING_CENTS = 490
  # Where the shop ships to (ISO 3166-1 alpha-2).
  COUNTRIES = %w[PT ES FR DE IE IT NL BE LU AT].freeze

  # The order page's URL. 32 random base58 characters (~187 bits): it cannot
  # be guessed, and it is the only way to look an order up from outside.
  has_secure_token :public_token, length: 32

  belongs_to :reservation
  belongs_to :cart, optional: true
  has_many :items, -> { order(:id) }, class_name: "OrderItem", dependent: :delete_all, inverse_of: :order

  # No status! / paid! helpers: the only way to change a status is transition_to!.
  enum :status, STATUSES.index_by(&:itself), instance_methods: false, validate: true

  validates :email, presence: true, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :shipping_name, :shipping_line1, :shipping_city, presence: true, length: { maximum: 100 }
  validates :shipping_line2, length: { maximum: 100 }
  validates :shipping_postal_code, presence: true, length: { maximum: 12 }
  validates :shipping_country, inclusion: { in: COUNTRIES, message: "is not a country we ship to" }
  validates :currency, inclusion: { in: [ CURRENCY ] }
  validates :items, presence: true
  validate :status_not_changed_directly, on: :update

  def self.allowed_sources(to)
    TRANSITIONS.select { |_from, targets| targets.include?(to) }.keys
  end

  # Builds an order from cart lines, pricing every line from its variant now.
  def self.from_cart(cart, **attributes)
    order = new(cart:, currency: CURRENCY, **attributes)
    cart.items.includes(variant: :product).each do |line|
      order.items.build(variant: line.variant, quantity: line.quantity)
    end
    order.subtotal_cents = order.items.sum(&:line_total_cents)
    order.shipping_cents = SHIPPING_CENTS
    order.total_cents = order.subtotal_cents + order.shipping_cents
    order
  end

  def can_transition_to?(to)
    TRANSITIONS.fetch(status, []).include?(to.to_s)
  end

  # Moves the order to `to` if, at that instant in the database, its status
  # allows it; extra attributes are written in the same UPDATE. Returns false
  # and changes nothing otherwise (a stale or out-of-order event, a race lost).
  def transition_to!(to, **attributes)
    to = to.to_s
    raise InvalidTransition, "unknown status #{to}" unless STATUSES.include?(to)

    now = Time.current
    moved = self.class.where(id:, status: self.class.allowed_sources(to))
                .update_all(attributes.merge(status: to, updated_at: now)) == 1
    reload
    moved
  end

  # Ends an unpaid order whose reservation ran out: the PaymentIntent is
  # cancelled first, so the buyer cannot pay for stock that went back on the
  # shelf. If Stripe says the payment already went through (or is still
  # processing), the order is left alone and the webhook settles it.
  def expire!
    return false unless can_transition_to?("expired")

    if stripe_payment_intent_id
      return false unless PaymentGateway.cancel_payment_intent(stripe_payment_intent_id) == "canceled"
    end
    self.class.transaction { transition_to!("expired") && reservation.release! }
  end

  private

  def status_not_changed_directly
    errors.add(:status, "can only change through transition_to!") if status_changed?
  end
end
