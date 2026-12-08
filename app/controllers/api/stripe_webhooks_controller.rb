module Api
  # Stripe's webhook endpoint. Authenticity comes from the signature (HMAC of
  # the raw body with the endpoint's secret), not from cookies, so the
  # cross-site concerns of the other writes do not apply here. Answers 200 as
  # soon as the event is recorded; ProcessStripeEventJob does the work.
  #
  # The body carries the buyer's name, email, billing address and card
  # fingerprint, none of which the shop keeps (ADR-0003). It is read only as
  # raw bytes, never parsed into params, so Rails' "Parameters:" log line,
  # its parse-error log (which dumps the whole body) and anything else that
  # reads params never see it. The log gets the event id and type.
  class StripeWebhooksController < ApplicationController
    wrap_parameters false

    def create
      secret = ENV["STRIPE_WEBHOOK_SECRET"]
      if secret.blank?
        return render_error(:service_unavailable, "webhooks_not_configured", "STRIPE_WEBHOOK_SECRET is not set")
      end

      event = verified_event(secret)
      return render_error(:bad_request, "invalid_signature", "The Stripe signature is missing or wrong") unless event

      record = StripeEvent.receive(event)
      logger.info("Stripe event #{record.stripe_id} (#{record.event_type}) received")
      render json: { received: true }
    end

    private

    # Runs before Rails would parse the body (for the log line and the params
    # wrapper): an empty set of body params leaves nothing to parse or print.
    def process_action(*)
      request.request_parameters = {}
      super
    end

    # Verifies the signature and its timestamp (Stripe's 5-minute tolerance
    # stops a captured request from being replayed later), then parses.
    def verified_event(secret)
      signature = request.headers["Stripe-Signature"]
      return if signature.blank?

      Stripe::Webhook::Signature.verify_header(request.raw_post, signature, secret,
                                               tolerance: Stripe::Webhook::DEFAULT_TOLERANCE)
      JSON.parse(request.raw_post)
    rescue Stripe::SignatureVerificationError, JSON::ParserError
      nil
    end
  end
end
