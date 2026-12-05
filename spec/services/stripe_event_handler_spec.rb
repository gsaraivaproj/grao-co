require "rails_helper"

# Events go through StripeEvent.receive and ProcessStripeEventJob, as they do
# behind the webhook endpoint (spec/support/stripe_webhooks.rb).
RSpec.describe StripeEventHandler do
  let(:variant) { create(:variant, stock: 10) }
  let(:cart) { create(:cart).tap { |cart| create(:cart_item, cart:, variant:, quantity: 2) } }
  let(:order) { create(:order, lines: { variant => 2 }, cart:, stripe_payment_intent_id: "pi_test_1") }

  def process(type, **options)
    process_stripe_event(type, payment_intent: order.stripe_payment_intent_id, **options)
  end

  describe "payment_intent.succeeded" do
    it "marks the order paid, keeps its stock sold and empties the cart it came from" do
      event = process("payment_intent.succeeded")

      expect(event.outcome).to eq("applied")
      expect(order.reload).to have_attributes(status: "paid", paid_at: be_present)
      expect(order.reservation.reload.committed_at).to be_present
      expect(variant.reload.stock).to eq(8)
      expect(cart.items.reload).to be_empty
    end

    it "pays an order whose previous attempt failed (another card)" do
      process("payment_intent.payment_failed")

      process("payment_intent.succeeded")

      expect(order.reload).to have_attributes(status: "paid", failure_message: nil)
    end
  end

  describe "payment_intent.payment_failed" do
    it "marks the order failed with the decline message and the card tried, keeping the stock held" do
      event = process("payment_intent.payment_failed")

      expect(event.outcome).to eq("applied")
      expect(order.reload).to have_attributes(status: "failed", failure_message: "Your card was declined.",
                                              payment_method_brand: "visa", payment_method_last4: "0002")
      expect(order.reservation.reload).to be_active
      expect(cart.items.reload.size).to eq(1)
    end
  end

  describe "payment_intent.canceled" do
    it "cancels the order and gives its stock back" do
      expect(process("payment_intent.canceled").outcome).to eq("applied")

      expect(order.reload.status).to eq("canceled")
      expect(variant.reload.stock).to eq(10)
    end

    it "is stale for an order the sweep already expired (it cancelled the PaymentIntent itself)" do
      stub_cancel_payment_intent("pi_test_1")
      order.expire!

      expect(process("payment_intent.canceled").outcome).to eq("stale")
      expect(order.reload.status).to eq("expired")
      expect(variant.reload.stock).to eq(10) # released once, by the sweep
    end
  end

  describe "charge.succeeded" do
    it "stores the card brand and last four on the order, so reads never call Stripe" do
      expect(process("charge.succeeded").outcome).to eq("applied")

      expect(order.reload).to have_attributes(payment_method_brand: "visa", payment_method_last4: "4242",
                                              status: "awaiting_payment")
    end
  end

  describe "charge.refunded" do
    it "marks a paid order refunded" do
      process("payment_intent.succeeded")

      expect(process("charge.refunded").outcome).to eq("applied")
      expect(order.reload).to have_attributes(status: "refunded", refunded_at: be_present)
    end

    it "leaves the status alone for a partial refund" do
      process("payment_intent.succeeded")
      event = stripe_event("charge.refunded", payment_intent: "pi_test_1")
      event["data"]["object"].merge!("refunded" => false, "amount_refunded" => 1000)

      perform_enqueued_jobs { StripeEvent.receive(event) }

      expect(order.reload.status).to eq("paid")
    end
  end

  describe "out of order and repeated events" do
    it "keeps a paid order paid when a failure from an earlier attempt arrives late" do
      process("payment_intent.succeeded")

      expect(process("payment_intent.payment_failed").outcome).to eq("stale")
      expect(order.reload).to have_attributes(status: "paid", failure_message: nil)
    end

    it "ends refunded when the refund arrives before the payment's own success event" do
      process("charge.refunded")
      expect(order.reload.status).to eq("refunded")
      expect(order.reservation.reload.committed_at).to be_present

      expect(process("payment_intent.succeeded").outcome).to eq("stale")
      expect(order.reload.status).to eq("refunded")
    end

    it "records the card whichever of charge.succeeded and payment_intent.succeeded comes first" do
      process("charge.succeeded")
      process("payment_intent.succeeded")

      expect(order.reload).to have_attributes(status: "paid", payment_method_last4: "4242")
    end

    it "applies an event once even when the same id is processed twice" do
      process("payment_intent.canceled", id: "evt_test_dup")
      variant.update!(stock: 3)

      perform_enqueued_jobs do
        StripeEvent.receive(stripe_event("payment_intent.canceled", payment_intent: "pi_test_1", id: "evt_test_dup"))
        ProcessStripeEventJob.perform_later(StripeEvent.sole)
      end

      expect(StripeEvent.count).to eq(1)
      expect(variant.reload.stock).to eq(3) # no second release
    end
  end

  it "acknowledges an event for an unknown PaymentIntent and logs it" do
    allow(Rails.logger).to receive(:warn)

    event = process_stripe_event("payment_intent.succeeded", payment_intent: "pi_nobody")

    expect(event.outcome).to eq("unknown_order")
    expect(Rails.logger).to have_received(:warn).with(/pi_nobody.*acknowledged and dropped/)
  end

  it "ignores event types the shop does not handle" do
    event = stripe_event("charge.succeeded", payment_intent: "pi_test_1").merge("type" => "charge.captured")

    perform_enqueued_jobs { StripeEvent.receive(event) }

    expect(StripeEvent.sole.outcome).to eq("ignored")
  end
end
