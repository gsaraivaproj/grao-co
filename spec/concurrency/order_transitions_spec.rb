require "rails_helper"

# Real threads on real connections: see spec/support/concurrency.rb.
RSpec.describe "Order transitions under concurrency", concurrency: true do
  it "lets exactly one of two competing moves win (payment arriving as the order expires)" do
    order = create(:order)

    results = in_parallel(6) do |index|
      Order.find(order.id).transition_to!(index.even? ? "paid" : "expired")
    end

    expect(results.count(true)).to eq(1)
    expect(order.reload.status).to be_in(%w[paid expired])
  end
end
