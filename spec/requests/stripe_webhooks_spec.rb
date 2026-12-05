require "rails_helper"

RSpec.describe "Stripe webhooks API" do
  let(:order) { create(:order, stripe_payment_intent_id: "pi_test_paid") }
  let(:event) { stripe_event("payment_intent.succeeded", payment_intent: order.stripe_payment_intent_id) }

  describe "POST /api/stripe/webhooks" do
    it "records a correctly signed event, queues it and answers 200 at once" do
      expect { deliver_stripe_event(event) }.to have_enqueued_job(ProcessStripeEventJob)

      expect(response).to have_http_status(:ok)
      expect(StripeEvent.sole).to have_attributes(stripe_id: event["id"], event_type: "payment_intent.succeeded",
                                                  payment_intent_id: "pi_test_paid", processed_at: nil)
      expect(order.reload.status).to eq("awaiting_payment") # the job does the work, not the request
    end

    it "marks the order paid once the queued job runs" do
      perform_enqueued_jobs { deliver_stripe_event(event) }

      expect(order.reload.status).to eq("paid")
      expect(StripeEvent.sole).to have_attributes(outcome: "applied", processed_at: be_present)
    end

    it "treats a redelivery of a processed event as a no-op" do
      perform_enqueued_jobs { deliver_stripe_event(event) }

      expect { deliver_stripe_event(event) }.not_to have_enqueued_job
      expect(response).to have_http_status(:ok)
      expect(StripeEvent.count).to eq(1)
    end

    it "queues a redelivered event again while it is still unprocessed (a lost job recovers)" do
      deliver_stripe_event(event)

      expect { deliver_stripe_event(event) }.to have_enqueued_job(ProcessStripeEventJob)
      perform_enqueued_jobs

      expect(StripeEvent.count).to eq(1)
      expect(order.reload.status).to eq("paid")
      expect(order.reservation.reload.committed_at).to be_present
    end

    it "rejects a payload signed with another secret" do
      deliver_stripe_event(event, secret: "whsec_someone_else")

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body).to eq(
        "error" => { "code" => "invalid_signature", "message" => "The Stripe signature is missing or wrong" }
      )
      expect(StripeEvent.count).to eq(0)
    end

    it "rejects a body changed after it was signed" do
      payload = event.to_json
      signature = stripe_signature(payload)
      tampered = payload.sub('"amount":8290', '"amount":1')

      deliver_stripe_event(tampered, signature:)

      expect(response).to have_http_status(:bad_request)
    end

    it "rejects a correctly signed request replayed after Stripe's 5-minute tolerance" do
      deliver_stripe_event(event, at: 6.minutes.ago)

      expect(response).to have_http_status(:bad_request)
    end

    it "rejects a request without a signature" do
      deliver_stripe_event(event, signature: false)

      expect(response).to have_http_status(:bad_request)
      expect(StripeEvent.count).to eq(0)
    end

    it "acknowledges an event for an unknown order instead of making Stripe retry it" do
      unknown = stripe_event("payment_intent.succeeded", payment_intent: "pi_from_another_shop")

      perform_enqueued_jobs { deliver_stripe_event(unknown) }

      expect(response).to have_http_status(:ok)
      expect(StripeEvent.sole).to have_attributes(outcome: "unknown_order", processed_at: be_present)
    end

    it "answers 503 when the webhook secret is not configured, so Stripe keeps the event" do
      without_stripe_keys { deliver_stripe_event(event) }

      expect(response).to have_http_status(:service_unavailable)
      expect(response.parsed_body.dig("error", "code")).to eq("webhooks_not_configured")
    end

    it "keeps no billing details or card data from the payload" do
      deliver_stripe_event(stripe_event("charge.succeeded", payment_intent: "pi_test_paid"))

      stored = StripeEvent.sole.attributes.to_json
      expect(stored).not_to include("Ana Ribeiro", "Rua das Flores", "fingerprint", "exp_year")
      expect(StripeEvent.sole.facts).to eq(
        "card_brand" => "visa", "card_last4" => "4242", "refunded" => false, "amount_refunded" => 0
      )
    end
  end
end
