require "rails_helper"

RSpec.describe DemoReset do
  before { CatalogSeed.new.call }

  let(:bag) { Variant.find_by!(sku: "HUI-WB-250") } # starts with 40
  let(:kilo) { Variant.find_by!(sku: "HUI-FL-1000") } # starts with 12

  def paid_order(lines)
    create(:order, lines:).tap do |order|
      order.transition_to!("paid", paid_at: Time.current)
      order.reservation.commit!
    end
  end

  describe ".run!" do
    it "puts every bag back to its catalog stock" do
      bag.update!(stock: 0)
      kilo.update!(stock: 3)

      described_class.run!

      expect(bag.reload.stock).to eq(40)
      expect(kilo.reload.stock).to eq(12)
    end

    it "leaves out what an active checkout holds, so its release ends at the catalog stock" do
      order = create(:order, lines: { bag => 3 }) # waiting for the card
      bag.update!(stock: 5)

      described_class.run!
      expect(bag.reload.stock).to eq(37)

      order.reservation.release!
      expect(bag.reload.stock).to eq(40)
    end

    it "removes finished orders from more than a day ago, with their reservations and Stripe events" do
      old_paid = travel_to(2.days.ago) { paid_order(bag => 1) }
      event = travel_to(2.days.ago) do
        StripeEvent.create!(stripe_id: "evt_old", event_type: "payment_intent.succeeded",
                            payment_intent_id: old_paid.stripe_payment_intent_id, processed_at: Time.current, outcome: "applied")
      end
      old_expired = travel_to(2.days.ago) do
        create(:order, :pending, lines: { kilo => 1 }).tap { |order| order.transition_to!("expired") && order.reservation.release! }
      end

      counts = described_class.run!.counts

      expect(counts).to include("orders_removed" => 2, "reservations_removed" => 2, "stripe_events_removed" => 1)
      expect(Order.where(id: [ old_paid.id, old_expired.id ])).to be_empty
      expect(Reservation.where(id: [ old_paid.reservation_id, old_expired.reservation_id ])).to be_empty
      expect(OrderItem.where(order_id: [ old_paid.id, old_expired.id ])).to be_empty
      expect(StripeEvent.where(id: event.id)).to be_empty
    end

    it "keeps orders from the last day, so their order pages keep working" do
      recent = travel_to(23.hours.ago) { paid_order(bag => 1) }

      described_class.run!

      expect(recent.reload).to be_present
    end

    it "keeps an old order whose reservation is still active: its payment may still arrive" do
      # A declined card a buyer is retrying, or a payment Stripe has not
      # confirmed yet: the expiry sweep, not the reset, decides its fate.
      waiting = travel_to(2.days.ago) { create(:order, status: "failed", lines: { bag => 1 }) }
      unprocessed = travel_to(2.days.ago) { StripeEvent.create!(stripe_id: "evt_pending", event_type: "charge.succeeded") }

      described_class.run!

      expect(waiting.reload.reservation).to be_active
      expect(unprocessed.reload).to be_present
    end

    it "removes carts whose cookie has expired, and only those" do
      old_cart = travel_to(31.days.ago) { create(:cart_item, variant: bag).cart }
      order = travel_to(31.days.ago) { create(:order, cart: old_cart, lines: { kilo => 1 }) }
      fresh_cart = travel_to(29.days.ago) { create(:cart) }

      described_class.run!

      expect(Cart.where(id: old_cart.id)).to be_empty
      expect(fresh_cart.reload).to be_present
      expect(order.reload.cart_id).to be_nil # an active order keeps its own lines
    end

    it "never calls Stripe" do
      travel_to(2.days.ago) { paid_order(bag => 1) }

      described_class.run!

      expect(a_request(:any, /stripe\.com/)).not_to have_been_made
    end

    it "records when it ran and what it did" do
      reset = described_class.run!

      expect(reset.ran_at).to be_within(1.second).of(Time.current)
      expect(reset.counts).to include("variants_restocked" => Variant.count, "orders_removed" => 0, "carts_removed" => 0)
    end
  end

  describe ".run_if_due" do
    it "runs when it never ran, and then not again for a day" do
      first = described_class.run_if_due

      expect(first).to be_a(described_class)
      expect(described_class.run_if_due).to be_nil
      travel(23.hours) { expect(described_class.run_if_due).to be_nil }
      travel(1.day + 1.minute) { expect(described_class.run_if_due).to be_a(described_class) }
      expect(described_class.count).to eq(2)
    end
  end
end
