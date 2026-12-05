require "rails_helper"

RSpec.describe ProcessStripeEventJob do
  let(:order) { create(:order, stripe_payment_intent_id: "pi_test_job") }
  let(:event) { StripeEvent.receive(stripe_event("payment_intent.succeeded", payment_intent: "pi_test_job")) }

  it "rolls everything back when handling fails, so the retry applies the event" do
    calls = 0
    allow(StripeEventHandler).to receive(:call).and_wrap_original do |original, *args|
      calls += 1
      raise ActiveRecord::ConnectionFailed, "database went away" if calls == 1

      original.call(*args)
    end
    order

    described_class.perform_now(event)
    expect(event.reload.processed_at).to be_nil
    expect(described_class).to have_been_enqueued.with(event).twice # on receipt, then the retry

    perform_enqueued_jobs

    expect(event.reload).to have_attributes(outcome: "applied", processed_at: be_present)
    expect(order.reload.status).to eq("paid")
  end

  it "does nothing for an event another run already processed" do
    order
    described_class.perform_now(event)
    allow(StripeEventHandler).to receive(:call)

    described_class.perform_now(event)

    expect(StripeEventHandler).not_to have_received(:call)
  end
end
