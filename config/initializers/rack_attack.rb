# Per-client rate limits, so one client cannot drain the stock with
# checkouts, flood Stripe with PaymentIntents in our name, or hammer the order
# lookup. Counters live in this process's memory: one machine serves the shop,
# and a restart forgetting them is harmless.
#
# Stripe's webhooks are not limited: they are signed, come in bursts after an
# outage, and a 429 would only make Stripe retry (and eventually disable the
# endpoint). The health checks are not limited either.
class Rack::Attack
  self.enabled = ENV["RATE_LIMITS"] != "off" # script/load/run turns them off
  cache.store = ActiveSupport::Cache::MemoryStore.new

  UNLIMITED_PATHS = %w[/up /api/health /api/stripe/webhooks].freeze

  # On Fly.io (where FLY_APP_NAME is set) the proxy puts the visitor's
  # address in Fly-Client-IP, overwriting whatever the client sent there.
  # Anywhere else the header could be forged, so it is ignored.
  def self.client_ip(request)
    fly_client_ip = request.get_header("HTTP_FLY_CLIENT_IP").presence if ENV["FLY_APP_NAME"].present?
    fly_client_ip || request.ip
  end

  def self.api_request?(request)
    request.path.start_with?("/api/") && !UNLIMITED_PATHS.include?(request.path)
  end

  # Everything under /api: generous enough for browsing, adding to the cart
  # and the order page's polling (one request every 2 seconds) all at once.
  throttle("api/ip", limit: 600, period: 5.minutes) do |request|
    client_ip(request) if api_request?(request)
  end

  # Each checkout reserves stock for 15 minutes and creates a PaymentIntent.
  # A buyer needs one or two; ten in ten minutes is far beyond that.
  throttle("checkout/ip", limit: 10, period: 10.minutes) do |request|
    client_ip(request) if request.post? && request.path == "/api/checkout"
  end

  # Adding, changing and removing cart lines.
  throttle("cart-writes/ip", limit: 60, period: 1.minute) do |request|
    client_ip(request) if !request.get? && request.path.start_with?("/api/cart/")
  end

  # The order lookup by token. Tokens cannot be guessed (~187 random bits);
  # this keeps anyone from trying anyway, while the order page's polling
  # (30 a minute while a payment is confirmed) stays well inside it.
  throttle("orders/ip", limit: 60, period: 1.minute) do |request|
    client_ip(request) if request.get? && request.path.start_with?("/api/orders/")
  end

  # The API's error shape, so the frontend shows the message like any other
  # error, and Retry-After says when to try again.
  self.throttled_responder = lambda do |request|
    match = request.env["rack.attack.match_data"]
    retry_after = match[:period] - (match[:epoch_time] % match[:period])
    body = { error: { code: "rate_limited", message: "Too many requests. Please wait #{retry_after} #{"second".pluralize(retry_after)} and try again." } }
    [ 429, { "content-type" => "application/json", "retry-after" => retry_after.to_s }, [ body.to_json ] ]
  end
end
