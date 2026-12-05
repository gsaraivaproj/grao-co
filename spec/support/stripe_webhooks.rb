# Stripe events built from the JSON fixtures in spec/fixtures/stripe (real
# payload shapes, test-mode ids) and signed here with the fake webhook secret,
# exactly as Stripe signs them: HMAC-SHA256 of "<timestamp>.<raw body>".
module StripeWebhooks
  FAKE_SECRET = "whsec_test_fake".freeze

  def stripe_event(type, payment_intent:, id: "evt_test_#{SecureRandom.hex(8)}", created: Time.current)
    json = Rails.root.join("spec/fixtures/stripe/#{type}.json").read
                .gsub("__EVENT_ID__", id)
                .gsub("__PAYMENT_INTENT__", payment_intent)
                .gsub("__CREATED__", created.to_i.to_s)
    JSON.parse(json)
  end

  def stripe_signature(payload, secret: FAKE_SECRET, at: Time.current)
    signature = Stripe::Webhook::Signature.compute_signature(at, payload, secret)
    Stripe::Webhook::Signature.generate_header(at, signature)
  end

  # POSTs the event to the webhook endpoint, signed unless told otherwise.
  def deliver_stripe_event(event, signature: nil, **signing)
    payload = event.is_a?(String) ? event : event.to_json
    headers = { "CONTENT_TYPE" => "application/json" }
    headers["Stripe-Signature"] = signature || stripe_signature(payload, **signing) unless signature == false
    post "/api/stripe/webhooks", params: payload, headers:
  end

  # Records and processes an event the way the endpoint and the job would.
  def process_stripe_event(type, payment_intent:, **options)
    record = nil
    perform_enqueued_jobs { record = StripeEvent.receive(stripe_event(type, payment_intent:, **options)) }
    record.reload
  end
end

RSpec.configure do |config|
  config.include StripeWebhooks
end
