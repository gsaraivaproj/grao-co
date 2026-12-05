# One line of an order, with the price and description it was bought at.
class OrderItem < ApplicationRecord
  belongs_to :order, inverse_of: :items
  belongs_to :variant

  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :unit_price_cents, numericality: { only_integer: true, greater_than: 0 }
  validates :product_name, :product_slug, :sku, :grind, :weight_grams, presence: true

  # Copies what the buyer saw from the variant, so later catalog edits do not
  # rewrite the order.
  def variant=(variant)
    super
    return unless variant

    self.product_name = variant.product.name
    self.product_slug = variant.product.slug
    self.sku = variant.sku
    self.grind = variant.grind
    self.weight_grams = variant.weight_grams
    self.unit_price_cents = variant.price_cents
  end

  def line_total_cents
    unit_price_cents * quantity
  end
end
