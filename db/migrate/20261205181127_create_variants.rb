class CreateVariants < ActiveRecord::Migration[8.1]
  def change
    create_table :variants do |t|
      # The unique (product_id, grind, weight_grams) index also serves lookups by product.
      t.references :product, null: false, index: false, foreign_key: { on_delete: :restrict }
      t.string :sku, null: false
      t.string :grind, null: false
      t.integer :weight_grams, null: false
      t.integer :price_cents, null: false
      t.integer :stock, null: false, default: 0
      t.timestamps

      t.index :sku, unique: true
      t.index %i[product_id grind weight_grams], unique: true, name: "index_variants_on_product_grind_weight"

      t.check_constraint "grind IN ('whole_bean', 'filter', 'espresso')", name: "variants_grind_allowed"
      t.check_constraint "weight_grams > 0", name: "variants_weight_positive"
      t.check_constraint "price_cents > 0", name: "variants_price_positive"
      t.check_constraint "stock >= 0", name: "variants_stock_not_negative"
    end
  end
end
