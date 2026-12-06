require "rails_helper"

# Real threads on real connections: see spec/support/concurrency.rb.
RSpec.describe "Stock reservations under concurrency", concurrency: true do
  it "lets exactly as many buyers through as there are bags when they race for the last ones" do
    variant = create(:variant, stock: 2)

    results = in_parallel(5) { Reservation.take!({ variant.id => 1 }) }

    expect(results.grep(Reservation).size).to eq(2)
    expect(results.grep(Reservation::InsufficientStock).size).to eq(3)
    expect(variant.reload.stock).to eq(0)
    expect(ReservationItem.where(variant:).sum(:quantity)).to eq(2)
  end

  it "gives the stock back once when two sweeps release the same reservation at the same time" do
    variant = create(:variant, stock: 5)
    reservation = Reservation.take!({ variant.id => 3 })

    results = in_parallel(4) { Reservation.find(reservation.id).release! }

    expect(results.count(true)).to eq(1)
    expect(variant.reload.stock).to eq(5)
  end

  it "does not deadlock when two checkouts take the same variants listed in opposite orders" do
    first = create(:variant, stock: 50)
    second = create(:variant, stock: 50)

    results = in_parallel(4) do |index|
      lines = index.even? ? { first.id => 1, second.id => 1 } : { second.id => 1, first.id => 1 }
      Reservation.take!(lines)
    end

    expect(results).to all(be_a(Reservation))
    expect([ first.reload.stock, second.reload.stock ]).to eq([ 46, 46 ])
  end
end
