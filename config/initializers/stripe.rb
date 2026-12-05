# Keys are read from the environment when a request is made (see
# PaymentGateway), so the app boots and serves the catalog without them.

# Retries reuse the request's idempotency key, so they never duplicate a charge.
Stripe.max_network_retries = 2
Stripe.open_timeout = 5
Stripe.read_timeout = 20
