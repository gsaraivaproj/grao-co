class CreateProducts < ActiveRecord::Migration[8.1]
  def change
    create_table :products do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.string :origin, null: false
      t.string :roast, null: false
      t.string :tasting_notes, array: true, null: false, default: []
      t.text :description, null: false
      t.timestamps

      t.index :slug, unique: true
      t.index :origin
      t.index :roast

      t.check_constraint "roast IN ('light', 'medium', 'dark')", name: "products_roast_allowed"
      t.check_constraint "cardinality(tasting_notes) > 0", name: "products_tasting_notes_present"
      t.check_constraint "slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'", name: "products_slug_format"
    end
  end
end
