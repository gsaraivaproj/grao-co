# A sellable SKU: one grind of one bag size of a product, with its own price and stock.
class Variant < ApplicationRecord
  GRINDS = %w[whole_bean filter espresso].freeze
  WEIGHTS_GRAMS = [ 250, 1000 ].freeze

  belongs_to :product, inverse_of: :variants

  enum :grind, GRINDS.index_by(&:itself), prefix: true, validate: true

  validates :sku, presence: true, uniqueness: true
  validates :grind, uniqueness: { scope: %i[product_id weight_grams] }
  validates :weight_grams, inclusion: { in: WEIGHTS_GRAMS }
  validates :price_cents, numericality: { only_integer: true, greater_than: 0 }
  validates :stock, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  def in_stock?
    stock.positive?
  end
end
