module Api
  # Stripe's webhook endpoint. Authenticity comes from the signature (HMAC of
  # the raw body with the endpoint's secret), not from cookies, so the
  # cross-site concerns of the other writes do not apply here. Answers 200 as
  # soon as the event is recorded; ProcessStripeEventJob does the work.
  class StripeWebhooksController < ApplicationController
    def create
      secret = ENV["STRIPE_WEBHOOK_SECRET"]
      if secret.blank?
        return render_error(:service_unavailable, "webhooks_not_configured", "STRIPE_WEBHOOK_SECRET is not set")
      end

      event = verified_event(secret)
      return render_error(:bad_request, "invalid_signature", "The Stripe signature is missing or wrong") unless event

      StripeEvent.receive(event)
      render json: { received: true }
    end

    private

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
