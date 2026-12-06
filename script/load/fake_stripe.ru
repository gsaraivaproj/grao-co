# A stand-in for Stripe's PaymentIntents API, for the load test only
# (script/load/run starts it with Puma and points the API at it through
# STRIPE_API_BASE, which PaymentGateway only accepts on a loopback address).
#
# Why not Stripe's test mode: a load test creates thousands of PaymentIntents,
# which would flood the test account's dashboard and run into Stripe's
# test-mode rate limit (about 25 requests per second), so the numbers would
# measure Stripe's limiter, not this app. Why not skip Stripe altogether: the
# call is the slowest step of a checkout and holds a Puma thread while it
# waits, so leaving it out would flatter the result. FAKE_STRIPE_LATENCY_MS
# (default 0) adds that wait back.
require "json"
require "securerandom"

latency = Integer(ENV.fetch("FAKE_STRIPE_LATENCY_MS", "0")) / 1000.0

payment_intent = lambda do |id, status, amount = 0|
  { id:, object: "payment_intent", status:, amount:, currency: "eur", client_secret: "#{id}_secret_#{SecureRandom.hex(12)}" }
end

answer = ->(body) { [ 200, { "content-type" => "application/json" }, [ JSON.generate(body) ] ] }

CANCEL = %r{\A/v1/payment_intents/([^/]+)/cancel\z}

run lambda { |env|
  request = Rack::Request.new(env)
  sleep(latency) if latency.positive?

  if request.post? && request.path_info == "/v1/payment_intents"
    answer.call(payment_intent.call("pi_fake_#{SecureRandom.hex(12)}", "requires_payment_method", request.POST["amount"].to_i))
  elsif request.post? && (match = CANCEL.match(request.path_info))
    answer.call(payment_intent.call(match[1], "canceled"))
  else
    [ 404, { "content-type" => "application/json" },
      [ JSON.generate(error: { type: "invalid_request_error", message: "fake Stripe: no route" }) ] ]
  end
}
