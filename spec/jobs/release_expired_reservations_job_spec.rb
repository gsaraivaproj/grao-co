require "rails_helper"

RSpec.describe ReleaseExpiredReservationsJob do
  let(:variant) { create(:variant, stock: 10) }

  it "gives back the stock of expired reservations only" do
    expired = Reservation.take!({ variant.id => 3 }, ttl: 1.minute)
    fresh = Reservation.take!({ variant.id => 2 })
    paid = Reservation.take!({ variant.id => 1 }, ttl: 1.minute).tap(&:commit!)

    travel 2.minutes do
      described_class.perform_now
    end

    expect(variant.reload.stock).to eq(7)
    expect(expired.reload.released_at).to be_present
    expect(fresh.reload).to be_active
    expect(paid.reload.released_at).to be_nil
  end

  it "releases nothing twice when it runs again" do
    Reservation.take!({ variant.id => 3 }, ttl: 1.minute)

    travel 2.minutes do
      2.times { described_class.perform_now }
    end

    expect(variant.reload.stock).to eq(10)
  end

  describe "with orders" do
    it "expires an unpaid order: cancels its PaymentIntent, then gives the stock back" do
      order = create(:order, :expiring, lines: { variant => 3 }, stripe_payment_intent_id: "pi_abandoned")
      cancel = stub_cancel_payment_intent("pi_abandoned")

      travel 2.minutes do
        described_class.perform_now
      end

      expect(cancel).to have_been_requested.once
      expect(order.reload.status).to eq("expired")
      expect(variant.reload.stock).to eq(10)
    end

    it "keeps the stock of an order whose payment Stripe says already succeeded" do
      order = create(:order, :expiring, lines: { variant => 3 }, stripe_payment_intent_id: "pi_just_paid")
      stub_cancel_payment_intent_refused("pi_just_paid", status: "succeeded")

      travel 2.minutes do
        described_class.perform_now
      end

      expect(order.reload.status).to eq("awaiting_payment")
      expect(variant.reload.stock).to eq(7)
    end

    it "skips an order while Stripe is unreachable and expires it on a later run" do
      order = create(:order, :expiring, lines: { variant => 3 }, stripe_payment_intent_id: "pi_later")
      other = create(:order, :expiring, lines: { variant => 1 }, stripe_payment_intent_id: "pi_other")
      stub_stripe_down(:post, "/payment_intents/pi_later/cancel")
      stub_cancel_payment_intent("pi_other")

      travel 2.minutes do
        described_class.perform_now
      end
      expect(order.reload.status).to eq("awaiting_payment")
      expect(other.reload.status).to eq("expired")

      stub_cancel_payment_intent("pi_later")
      travel 3.minutes do
        described_class.perform_now
      end
      expect(order.reload.status).to eq("expired")
      expect(variant.reload.stock).to eq(10)
    end
  end

  it "is scheduled every minute in development and production" do
    %w[development production].each do |env|
      task = Rails.application.config_for(:recurring, env:).fetch(:release_expired_reservations)

      expect(task).to include(class: described_class.name, schedule: "every minute")
    end
  end
end
