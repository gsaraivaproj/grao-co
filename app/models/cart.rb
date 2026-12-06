# An anonymous shopping cart. The browser holds its token in a signed cookie;
# the server owns the contents and always prices them from the variants.
class Cart < ApplicationRecord
  has_secure_token :token, length: 32

  has_many :items, -> { order(:id) }, class_name: "CartItem", dependent: :delete_all, inverse_of: :cart

  def subtotal_cents
    items.sum(&:line_total_cents)
  end

  def item_count
    items.sum(&:quantity)
  end
end
