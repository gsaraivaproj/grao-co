require "rails_helper"

RSpec.describe Product do
  it "has a valid factory" do
    expect(build(:product)).to be_valid
  end

  describe "validations" do
    it "requires the descriptive fields" do
      product = build(:product, name: "", origin: "", description: "", tasting_notes: [])

      expect(product).not_to be_valid
      expect(product.errors.attribute_names).to include(:name, :origin, :description, :tasting_notes)
    end

    it "only accepts the known roasts" do
      product = build(:product, roast: "burnt")

      expect(product).not_to be_valid
      expect(product.errors[:roast]).to be_present
    end

    it "requires a unique, URL-safe slug" do
      create(:product, slug: "huila-pitalito")

      expect(build(:product, slug: "huila-pitalito")).not_to be_valid
      expect(build(:product, slug: "Huila Pitalito")).not_to be_valid
    end
  end

  describe "database constraints (what holds even when validations are skipped)" do
    let(:product) { create(:product) }

    it "rejects an unknown roast" do
      expect { product.update_column(:roast, "burnt") }.to raise_error(ActiveRecord::CheckViolation)
    end

    it "rejects empty tasting notes" do
      expect { product.update_column(:tasting_notes, []) }.to raise_error(ActiveRecord::CheckViolation)
    end

    it "rejects a slug that is not URL-safe" do
      expect { product.update_column(:slug, "Not A Slug") }.to raise_error(ActiveRecord::CheckViolation)
    end

    it "rejects a missing name" do
      expect { product.update_column(:name, nil) }.to raise_error(ActiveRecord::NotNullViolation)
    end

    it "rejects a duplicate slug" do
      other = create(:product)

      expect { other.update_column(:slug, product.slug) }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe "deleting" do
    it "is refused while the product still has variants" do
      product = create(:product)
      create(:variant, product:)

      expect(product.destroy).to be(false)
      expect(product.errors[:base]).to be_present
    end
  end
end
