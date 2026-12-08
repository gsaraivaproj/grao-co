require "rails_helper"

# ADR-0003: the shop keeps only the facts it acts on. These examples capture
# everything Rails, Active Job and the app log while a webhook is received and
# processed, at the development level (debug) and at the production default
# (info), and check that the payload's personal and card data is not in it.
RSpec.describe "Stripe webhook logging" do
  # Fake billing details unlike the order's own shipping address, so a match
  # can only come from the payload.
  BILLING = {
    "name" => "Marta Fictícia", "email" => "marta@example.test", "phone" => "+351 910 000 000",
    "address" => { "line1" => "Travessa do Ensaio 99", "city" => "Lisboa", "postal_code" => "1100-999", "country" => "PT" }
  }.freeze
  FINGERPRINT = "fp_fake_Zq81xLw".freeze
  PAYLOAD_SECRETS = [
    "Marta", "marta@example.test", "910 000 000", "Travessa do Ensaio", "1100-999", FINGERPRINT, "billing_details", "exp_year"
  ].freeze

  let!(:order) { create(:order, stripe_payment_intent_id: "pi_test_logged") }
  let(:event) do
    stripe_event("charge.succeeded", payment_intent: order.stripe_payment_intent_id).tap do |event|
      charge = event.dig("data", "object")
      charge["billing_details"] = BILLING
      charge["payment_method_details"]["card"]["fingerprint"] = FINGERPRINT
    end
  end

  %i[debug info].each do |level|
    context "at the #{level} log level" do
      it "logs the event id and type, never the billing address or the card fingerprint" do
        log = capture_log(level) { perform_enqueued_jobs { deliver_stripe_event(event) } }

        expect(response).to have_http_status(:ok)
        expect(order.reload.payment_method_last4).to eq("4242") # the event really was processed
        expect(log).to include(event["id"], "charge.succeeded")
        expect(log).not_to include(*PAYLOAD_SECRETS)
      end

      it "logs a failing job's retry without the payload" do
        allow(StripeEventHandler).to receive(:call).and_raise(ActiveRecord::ConnectionNotEstablished, "database is down")

        log = capture_log(level) do
          deliver_stripe_event(event)
          ProcessStripeEventJob.perform_now(StripeEvent.sole) # fails once and schedules a retry
        end

        expect(log).to include("Retrying ProcessStripeEventJob", "database is down")
        expect(log).not_to include(*PAYLOAD_SECRETS)
      end
    end
  end

  it "does not log the raw body of a request whose JSON cannot be parsed" do
    broken = event.to_json.delete_suffix("}")

    log = capture_log(:debug) { deliver_stripe_event(broken) }

    expect(response).to have_http_status(:bad_request)
    expect(log).not_to include(*PAYLOAD_SECRETS)
  end

  # Everything every logger writes (requests, SQL, jobs, the app) goes through
  # Rails.logger, so a second sink on it sees all of it.
  def capture_log(level)
    output = StringIO.new
    sink = ActiveSupport::Logger.new(output, level:)
    Rails.logger.broadcast_to(sink)
    yield
    output.string
  ensure
    Rails.logger.stop_broadcasting_to(sink)
  end
end
