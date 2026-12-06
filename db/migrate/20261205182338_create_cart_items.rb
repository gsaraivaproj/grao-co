class CreateCartItems < ActiveRecord::Migration[8.1]
  def change
    # No price column on purpose: a cart line always shows the variant's current price.
    create_table :cart_items do |t|
      # The unique (cart_id, variant_id) index also serves lookups by cart.
      t.references :cart, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :variant, null: false, foreign_key: { on_delete: :restrict }
      t.integer :quantity, null: false
      t.timestamps

      t.index %i[cart_id variant_id], unique: true
      t.check_constraint "quantity > 0", name: "cart_items_quantity_positive"
    end
  end
end
