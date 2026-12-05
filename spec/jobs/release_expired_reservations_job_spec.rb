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

  it "is scheduled every minute in development and production" do
    %w[development production].each do |env|
      task = Rails.application.config_for(:recurring, env:).fetch(:release_expired_reservations)

      expect(task).to include(class: described_class.name, schedule: "every minute")
    end
  end
end
