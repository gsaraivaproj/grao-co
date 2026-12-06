require "rails_helper"

RSpec.describe Variant do
  it "has a valid factory" do
    expect(build(:variant)).to be_valid
  end

  describe "validations" do
    it "only accepts the known grinds" do
      expect(build(:variant, grind: "turkish")).not_to be_valid
    end

    it "only accepts the bag sizes the shop sells" do
      expect(build(:variant, weight_grams: 500)).not_to be_valid
    end

    it "requires a positive whole price in cents" do
      expect(build(:variant, price_cents: 0)).not_to be_valid
      expect(build(:variant, price_cents: 12.5)).not_to be_valid
    end

    it "does not allow negative stock" do
      expect(build(:variant, stock: -1)).not_to be_valid
      expect(build(:variant, stock: 0)).to be_valid
    end

    it "requires a unique SKU" do
      create(:variant, sku: "HUILA-WB-250")

      expect(build(:variant, sku: "HUILA-WB-250")).not_to be_valid
    end

    it "allows one variant per grind and weight of a product" do
      existing = create(:variant, grind: "filter", weight_grams: 1000)

      duplicate = build(:variant, product: existing.product, grind: "filter", weight_grams: 1000)
      other_size = build(:variant, product: existing.product, grind: "filter", weight_grams: 250)

      expect(duplicate).not_to be_valid
      expect(other_size).to be_valid
    end
  end

  describe "database constraints (what holds even when validations are skipped)" do
    let(:variant) { create(:variant) }

    it "rejects a zero or negative price" do
      expect { variant.update_column(:price_cents, 0) }.to raise_error(ActiveRecord::CheckViolation)
    end

    it "rejects negative stock" do
      expect { variant.update_column(:stock, -1) }.to raise_error(ActiveRecord::CheckViolation)
    end

    it "rejects an unknown grind" do
      expect { variant.update_column(:grind, "turkish") }.to raise_error(ActiveRecord::CheckViolation)
    end

    it "rejects a non-positive weight" do
      expect { variant.update_column(:weight_grams, 0) }.to raise_error(ActiveRecord::CheckViolation)
    end

    it "rejects a duplicate SKU" do
      other = create(:variant)

      expect { other.update_column(:sku, variant.sku) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "rejects a second variant with the same grind and weight" do
      other = create(:variant, product: variant.product, grind: "espresso")

      expect { other.update_column(:grind, variant.grind) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "rejects a variant whose product does not exist" do
      expect { variant.update_column(:product_id, Product.maximum(:id) + 1) }
        .to raise_error(ActiveRecord::InvalidForeignKey)
    end

    it "rejects a missing price" do
      expect { variant.update_column(:price_cents, nil) }.to raise_error(ActiveRecord::NotNullViolation)
    end
  end

  describe "#in_stock?" do
    it "is true only while there is stock left" do
      expect(build(:variant, stock: 1)).to be_in_stock
      expect(build(:variant, :sold_out)).not_to be_in_stock
    end
  end
end
