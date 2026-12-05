class ReservationItem < ApplicationRecord
  belongs_to :reservation, inverse_of: :items
  belongs_to :variant

  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
end
