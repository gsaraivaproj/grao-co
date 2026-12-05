class CartItem < ApplicationRecord
  belongs_to :cart, inverse_of: :items
  belongs_to :variant

  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :variant_id, uniqueness: { scope: :cart_id }
  validate :quantity_within_stock, if: -> { will_save_change_to_quantity? || will_save_change_to_variant_id? }

  def unit_price_cents
    variant.price_cents
  end

  def line_total_cents
    unit_price_cents * quantity
  end

  # False when stock dropped below the quantity after the item was added.
  def available?
    quantity <= variant.stock
  end

  private

  # Advisory: the cart does not reserve stock. Checkout decrements stock with a
  # conditional update, which is what actually prevents overselling.
  def quantity_within_stock
    return if variant.nil? || quantity.nil? || quantity <= variant.stock

    message = variant.stock.zero? ? "is sold out" : "only #{variant.stock} left"
    errors.add(:quantity, :insufficient_stock, message:)
  end
end
