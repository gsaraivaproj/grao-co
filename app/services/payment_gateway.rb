# The only place that calls Stripe's API. Callers get plain values back and two
# errors: NotConfigured (no secret key in this environment) and Unavailable
# (Stripe could not be reached or refused the request). Card details never pass
# through here: the browser sends them straight to Stripe.
module PaymentGateway
  class NotConfigured < StandardError; end
  class Unavailable < StandardError; end

  PaymentIntent = Data.define(:id, :client_secret, :status)

  module_function

  def configured?
    secret_key.present?
  end

  # The idempotency key is tied to the order, so a retry (the Stripe client's
  # own retries on a timeout, or ours) returns the same PaymentIntent instead
  # of creating a second charge for the same order. It uses the order's random
  # public token, not its id: ids restart in every database (a reset
  # development database, another environment on the same Stripe account),
  # and Stripe remembers a key for 24 hours, so "order-1" would be refused, or
  # worse, answered with another database's PaymentIntent.
  def create_payment_intent(order)
    intent = client.v1.payment_intents.create(
      {
        amount: order.total_cents,
        currency: order.currency,
        # Which methods the Payment Element offers is set in the Stripe
        # Dashboard: the API version this client pins (stripe 21) refuses
        # payment_method_types. A method that needs a redirect returns to the
        # order page, which waits for the webhook like any other payment.
        automatic_payment_methods: { enabled: true },
        description: "Grão & Co. order #{order.id}",
        metadata: { order_id: order.id }
      },
      { idempotency_key: "order-#{order.public_token}-payment-intent" }
    )
    PaymentIntent.new(id: intent.id, client_secret: intent.client_secret, status: intent.status)
  rescue Stripe::StripeError => error
    Rails.logger.error("Stripe refused the PaymentIntent for order #{order.id}: #{error.class}: #{error.message}")
    raise Unavailable, error.message
  end

  # Cancels a PaymentIntent and returns its status afterwards. Cancelling one
  # that is already cancelled, paid or processing is not an error here: Stripe
  # refuses it, and the PaymentIntent's real status is returned instead.
  def cancel_payment_intent(id)
    client.v1.payment_intents.cancel(id, { cancellation_reason: "abandoned" }).status
  rescue Stripe::InvalidRequestError => error
    raise Unavailable, error.message unless error.code == "payment_intent_unexpected_state"

    client.v1.payment_intents.retrieve(id).status
  rescue Stripe::StripeError => error
    raise Unavailable, error.message
  end

  CLIENT_LOCK = Mutex.new

  # One client per process, shared by every Puma thread (Stripe's client is
  # thread-safe), rebuilt only if the key or base changes. A new client per
  # call made concurrent Stripe calls queue behind each other: the load test
  # measured three threads taking 0.92 s for three 0.3 s calls, against
  # 0.31 s with a shared client, so checkouts ran one at a time per process.
  def client
    raise NotConfigured, "STRIPE_SECRET_KEY is not set" unless configured?

    settings = [ secret_key, api_base ]
    CLIENT_LOCK.synchronize do
      @client = nil unless @client_settings == settings
      @client_settings = settings
      @client ||= Stripe::StripeClient.new(secret_key, api_base: settings.last)
    end
  end

  # STRIPE_API_BASE points the client at a stand-in for Stripe, which the load
  # test uses (script/load). Only a loopback address is accepted, so a stray
  # variable can never send the secret key to another host. Unset, the client
  # talks to Stripe.
  LOOPBACK_HOSTS = %w[localhost 127.0.0.1 ::1 [::1]].freeze

  def api_base
    base = ENV["STRIPE_API_BASE"].presence
    return if base.nil?

    host = URI.parse(base).host
    raise NotConfigured, "STRIPE_API_BASE must be a loopback address, got #{host.inspect}" unless LOOPBACK_HOSTS.include?(host)

    base
  end

  def secret_key
    ENV["STRIPE_SECRET_KEY"]
  end
end
