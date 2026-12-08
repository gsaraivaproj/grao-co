require "rails_helper"

RSpec.describe ResetDemoJob do
  before { CatalogSeed.new.call }

  it "resets the demo once a day however often it runs" do
    variant = Variant.find_by!(sku: "HUI-WB-250")
    variant.update!(stock: 1)

    described_class.perform_now
    expect(variant.reload.stock).to eq(40)
    variant.update!(stock: 1)
    described_class.perform_now

    expect(variant.reload.stock).to eq(1)
    expect(DemoReset.count).to eq(1)

    travel(1.day + 1.minute) { described_class.perform_now }
    expect(variant.reload.stock).to eq(40)
  end

  it "is scheduled in production" do
    recurring = Rails.application.config_for(:recurring, env: "production")

    expect(recurring[:reset_demo]).to include(class: "ResetDemoJob")
  end
end
