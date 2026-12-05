class CreateOrderItems < ActiveRecord::Migration[8.1]
  def change
    # Unlike a cart line, an order line keeps the price and description it was
    # bought at: the catalog may change later, the order must not.
    create_table :order_items do |t|
      # The unique (order_id, variant_id) index also serves lookups by order.
      t.references :order, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :variant, null: false, foreign_key: { on_delete: :restrict }
      t.string :product_name, null: false
      t.string :product_slug, null: false
      t.string :sku, null: false
      t.string :grind, null: false
      t.integer :weight_grams, null: false
      t.integer :unit_price_cents, null: false
      t.integer :quantity, null: false
      t.timestamps

      t.index %i[order_id variant_id], unique: true
      t.check_constraint "unit_price_cents > 0", name: "order_items_price_positive"
      t.check_constraint "quantity > 0", name: "order_items_quantity_positive"
    end
  end
end
