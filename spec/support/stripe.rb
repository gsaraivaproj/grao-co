require "webmock/rspec"

# No spec reaches the network: WebMock refuses any request that was not
# stubbed. Stripe is configured with fake keys, and each spec stubs exactly the
# Stripe calls it expects.
module StripeStubs
  STRIPE_API = "https://api.stripe.com/v1".freeze

  def stripe_payment_intent(id: "pi_test_123", status: "requires_payment_method", **attributes)
    { id:, object: "payment_intent", status:, client_secret: "#{id}_secret_test", amount: 0, currency: "eur" }
      .merge(attributes)
  end

  def stub_create_payment_intent(id: "pi_test_123", **attributes)
    stub_request(:post, "#{STRIPE_API}/payment_intents")
      .to_return_json(status: 200, body: stripe_payment_intent(id:, **attributes))
  end

  def stub_cancel_payment_intent(id, status: "canceled")
    stub_request(:post, "#{STRIPE_API}/payment_intents/#{id}/cancel")
      .to_return_json(status: 200, body: stripe_payment_intent(id:, status:))
  end

  # Stripe's answer when cancelling a PaymentIntent that already succeeded.
  def stub_cancel_payment_intent_refused(id, status:)
    stub_request(:post, "#{STRIPE_API}/payment_intents/#{id}/cancel").to_return_json(
      status: 400,
      body: { error: { type: "invalid_request_error", code: "payment_intent_unexpected_state",
                       message: "You cannot cancel this PaymentIntent because it has a status of #{status}." } }
    )
    stub_request(:get, "#{STRIPE_API}/payment_intents/#{id}")
      .to_return_json(status: 200, body: stripe_payment_intent(id:, status:))
  end

  def stub_stripe_down(method, path)
    stub_request(method, "#{STRIPE_API}#{path}").to_return_json(
      status: 500, body: { error: { type: "api_error", message: "Something went wrong on Stripe's end." } }
    )
  end

  def without_stripe_keys(&)
    keys = ENV.slice("STRIPE_SECRET_KEY", "STRIPE_WEBHOOK_SECRET")
    keys.each_key { |key| ENV.delete(key) }
    yield
  ensure
    ENV.update(keys)
  end
end

RSpec.configure do |config|
  config.include StripeStubs

  # Per example, because dotenv restores ENV after every example.
  config.before do
    # Stripe's client retries server errors; no need to wait between tries in specs.
    allow(Stripe::APIRequestor).to receive(:sleep_time).and_return(0)
    ENV["STRIPE_SECRET_KEY"] = "sk_test_fake"
    ENV["STRIPE_WEBHOOK_SECRET"] = "whsec_test_fake"
  end
end
