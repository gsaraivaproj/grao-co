require "rails_helper"

RSpec.describe CartItem do
  it "prices the line from the variant's current price" do
    variant = create(:variant, price_cents: 1450)
    item = create(:cart_item, variant:, quantity: 2)

    variant.update!(price_cents: 1600)

    expect(item.reload.line_total_cents).to eq(3200)
  end

  it "cannot hold more than the variant's stock" do
    item = build(:cart_item, variant: create(:variant, stock: 2), quantity: 3)

    expect(item).not_to be_valid
    expect(item.errors.of_kind?(:quantity, :insufficient_stock)).to be(true)
    expect(item.errors.full_messages).to include("Quantity only 2 left")
  end

  it "is reported unavailable when stock drops below its quantity" do
    variant = create(:variant, stock: 5)
    item = create(:cart_item, variant:, quantity: 3)

    variant.update!(stock: 2)

    expect(item.reload).not_to be_available
  end

  describe "database constraints" do
    it "rejects a zero quantity" do
      item = create(:cart_item)

      expect { item.update_column(:quantity, 0) }.to raise_error(ActiveRecord::CheckViolation)
    end

    it "rejects a second row for the same variant in a cart" do
      item = create(:cart_item)
      other = create(:cart_item, cart: item.cart)

      expect { other.update_column(:variant_id, item.variant_id) }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end
end
