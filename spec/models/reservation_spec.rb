require "rails_helper"

RSpec.describe Reservation do
  let(:huila) { create(:variant, stock: 5) }
  let(:sumatra) { create(:variant, stock: 2) }

  describe ".take!" do
    it "takes the stock of every line and expires in 15 minutes" do
      freeze_time do
        reservation = described_class.take!({ huila.id => 2, sumatra.id => 1 })

        expect(reservation.expires_at).to eq(15.minutes.from_now)
        expect(reservation.items.pluck(:variant_id, :quantity)).to contain_exactly([ huila.id, 2 ], [ sumatra.id, 1 ])
        expect(huila.reload.stock).to eq(3)
        expect(sumatra.reload.stock).to eq(1)
      end
    end

    it "takes the last unit, so the stock can reach zero" do
      described_class.take!({ sumatra.id => 2 })

      expect(sumatra.reload.stock).to eq(0)
    end

    it "takes nothing at all when one line is short, and names that variant" do
      expect { described_class.take!({ huila.id => 2, sumatra.id => 3 }) }
        .to raise_error(described_class::InsufficientStock) { |error| expect(error.variant).to eq(sumatra) }

      expect(huila.reload.stock).to eq(5)
      expect(sumatra.reload.stock).to eq(2)
      expect(described_class.count).to eq(0)
    end

    it "refuses an empty checkout" do
      expect { described_class.take!({}) }.to raise_error(ArgumentError)
    end
  end

  describe "#release!" do
    it "gives the stock back" do
      reservation = described_class.take!({ huila.id => 2, sumatra.id => 1 })

      expect(reservation.release!).to be(true)
      expect(reservation).not_to be_active
      expect(huila.reload.stock).to eq(5)
      expect(sumatra.reload.stock).to eq(2)
    end

    it "gives the stock back only once, however often it is called" do
      reservation = described_class.take!({ huila.id => 2 })
      reservation.release!

      expect(reservation.release!).to be(false)
      expect(described_class.find(reservation.id).release!).to be(false) # a stale copy, as another process holds
      expect(huila.reload.stock).to eq(5)
    end

    it "keeps the stock of a committed (paid) reservation" do
      reservation = described_class.take!({ huila.id => 2 })
      reservation.commit!

      expect(reservation.release!).to be(false)
      expect(huila.reload.stock).to eq(3)
    end
  end

  describe "#commit!" do
    it "cannot commit a reservation that was already released" do
      reservation = described_class.take!({ huila.id => 2 })
      reservation.release!

      expect(reservation.commit!).to be(false)
      expect(reservation.committed_at).to be_nil
    end
  end

  describe ".expired" do
    it "lists active reservations past their expiry only" do
      expired = described_class.take!({ huila.id => 1 }, ttl: 1.minute)
      fresh = described_class.take!({ huila.id => 1 })
      committed = described_class.take!({ huila.id => 1 }, ttl: 1.minute).tap(&:commit!)

      travel 2.minutes do
        expect(described_class.expired).to contain_exactly(expired)
        expect(described_class.expired).not_to include(fresh, committed)
      end
    end
  end

  describe "database constraints" do
    it "rejects a reservation that is both released and committed" do
      reservation = described_class.take!({ huila.id => 1 })

      expect { reservation.update_columns(released_at: Time.current, committed_at: Time.current) }
        .to raise_error(ActiveRecord::CheckViolation)
    end

    it "never lets stock go negative, even if the conditional update were skipped" do
      expect { huila.update_column(:stock, -1) }.to raise_error(ActiveRecord::CheckViolation)
    end
  end
end
