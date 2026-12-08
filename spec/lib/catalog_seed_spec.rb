require "rails_helper"

RSpec.describe CatalogSeed do
  subject(:seed) { described_class.new }

  it "creates the 12 coffees, each in every grind and both bag sizes" do
    seed.call

    expect(Product.count).to eq(12)
    expect(Variant.count).to eq(12 * Variant::GRINDS.size * Variant::WEIGHTS_GRAMS.size)
    Product.includes(:variants).find_each do |product|
      combos = product.variants.map { |variant| [ variant.grind, variant.weight_grams ] }
      expect(combos).to match_array(Variant::GRINDS.product(Variant::WEIGHTS_GRAMS))
    end
  end

  it "ships artwork for every coffee" do
    seed.call

    Product.pluck(:slug).each do |slug|
      expect(Rails.root.join("public/artwork/#{slug}.svg")).to exist
    end
  end

  it "does not duplicate anything or refill stock when run again" do
    seed.call
    Variant.find_by!(sku: "HUI-WB-250").update!(stock: 3)

    expect { seed.call }.not_to change { [ Product.count, Variant.count ] }
    expect(Variant.find_by!(sku: "HUI-WB-250").stock).to eq(3)
  end

  it "knows the stock every bag starts with, which is what a new variant gets" do
    seed.call

    expect(seed.starting_stock).to eq(Variant.pluck(:sku, :stock).to_h)
    expect(seed.starting_stock.values_at("HUI-WB-250", "HUI-ES-1000")).to eq([ 40, 12 ])
  end
end
