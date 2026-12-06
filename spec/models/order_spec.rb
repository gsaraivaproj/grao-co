require "rails_helper"

RSpec.describe Order do
  it "has a valid factory that holds the stock of its lines" do
    variant = create(:variant, stock: 5)

    order = create(:order, lines: { variant => 2 })

    expect(order).to be_valid
    expect(variant.reload.stock).to eq(3)
  end

  describe "state machine" do
    allowed = {
      "pending" => %w[awaiting_payment canceled expired],
      "awaiting_payment" => %w[paid failed canceled expired],
      "failed" => %w[paid failed canceled expired],
      "paid" => %w[refunded],
      "expired" => [],
      "canceled" => [],
      "refunded" => []
    }

    allowed.each do |from, targets|
      targets.each do |to|
        it "moves from #{from} to #{to}" do
          order = create(:order, status: from)

          expect(order.transition_to!(to)).to be(true)
          expect(order.status).to eq(to)
        end
      end

      (described_class::STATUSES - targets).each do |to|
        it "refuses to move from #{from} to #{to}" do
          order = create(:order, status: from)

          expect(order.transition_to!(to)).to be(false)
          expect(order.reload.status).to eq(from)
        end
      end
    end

    it "writes extra attributes in the same update, only when the move is allowed" do
      order = create(:order, :pending)

      order.transition_to!("awaiting_payment", stripe_payment_intent_id: "pi_new")
      expect(order.stripe_payment_intent_id).to eq("pi_new")

      expect(order.transition_to!("pending", stripe_payment_intent_id: "pi_other")).to be(false)
      expect(order.reload.stripe_payment_intent_id).to eq("pi_new")
    end

    it "judges the move by the status in the database, not a stale copy in memory" do
      order = create(:order)
      stale = described_class.find(order.id)
      order.transition_to!("paid")

      expect(stale.transition_to!("expired")).to be(false)
      expect(order.reload.status).to eq("paid")
    end

    it "rejects an unknown status" do
      expect { create(:order).transition_to!("shipped") }.to raise_error(described_class::InvalidTransition)
    end

    it "cannot be moved by assigning the status directly" do
      order = create(:order)
      order.status = "paid"

      expect(order).not_to be_valid
      expect(order.errors[:status]).to include("can only change through transition_to!")
      expect(order).not_to respond_to(:paid!)
    end
  end

  describe ".from_cart" do
    it "prices every line from the variant and adds flat shipping" do
      cart = create(:cart)
      create(:cart_item, cart:, variant: create(:variant, price_cents: 1450), quantity: 2)
      create(:cart_item, cart:, variant: create(:variant, price_cents: 4900), quantity: 1)

      order = described_class.from_cart(cart)

      expect(order.subtotal_cents).to eq(7800)
      expect(order.shipping_cents).to eq(490)
      expect(order.total_cents).to eq(8290)
    end

    it "keeps the price and description a line was bought at when the catalog changes later" do
      variant = create(:variant, price_cents: 1450, sku: "HUI-WB-250")
      order = create(:order, lines: { variant => 1 })

      variant.update!(price_cents: 1900, sku: "HUI-WB-250-NEW")

      expect(order.items.sole).to have_attributes(unit_price_cents: 1450, sku: "HUI-WB-250")
      expect(order.reload.total_cents).to eq(1450 + 490)
    end
  end

  describe "validations" do
    it "requires a deliverable address and a plausible email" do
      order = build(:order, email: "not-an-email", shipping_name: "", shipping_country: "US")

      expect(order).not_to be_valid
      expect(order.errors.full_messages).to include(
        "Email is invalid", "Shipping name can't be blank", "Shipping country is not a country we ship to"
      )
    end
  end

  describe "#expire!" do
    it "cancels the PaymentIntent, then gives the stock back" do
      variant = create(:variant, stock: 5)
      order = create(:order, lines: { variant => 2 }, stripe_payment_intent_id: "pi_late")
      cancel = stub_cancel_payment_intent("pi_late")

      expect(order.expire!).to be(true)

      expect(cancel).to have_been_requested.once
      expect(order.status).to eq("expired")
      expect(variant.reload.stock).to eq(5)
    end

    it "leaves the order alone when Stripe says the payment already went through" do
      variant = create(:variant, stock: 5)
      order = create(:order, lines: { variant => 2 }, stripe_payment_intent_id: "pi_paid")
      stub_cancel_payment_intent_refused("pi_paid", status: "succeeded")

      expect(order.expire!).to be(false)

      expect(order.reload.status).to eq("awaiting_payment")
      expect(variant.reload.stock).to eq(3)
      expect(order.reservation).to be_active
    end

    it "expires a pending order (no PaymentIntent yet) without calling Stripe" do
      order = create(:order, :pending)

      expect(order.expire!).to be(true)
      expect(order.reservation.reload.released_at).to be_present
    end

    it "does nothing for a paid order" do
      order = create(:order, status: "paid")

      expect(order.expire!).to be(false)
    end
  end

  describe "database constraints" do
    it "rejects a total that does not add up" do
      order = create(:order)

      expect { order.update_column(:total_cents, order.total_cents + 1) }.to raise_error(ActiveRecord::CheckViolation)
    end

    it "rejects an unknown status" do
      expect { create(:order).update_column(:status, "shipped") }.to raise_error(ActiveRecord::CheckViolation)
    end

    it "rejects an order waiting for payment without a PaymentIntent" do
      expect { create(:order, :pending).update_column(:status, "awaiting_payment") }
        .to raise_error(ActiveRecord::CheckViolation)
    end

    it "rejects a second order on the same reservation" do
      order = create(:order)

      expect { create(:order, reservation: order.reservation) }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end
end
