class CreateReservationItems < ActiveRecord::Migration[8.1]
  def change
    create_table :reservation_items do |t|
      # The unique (reservation_id, variant_id) index also serves lookups by reservation.
      t.references :reservation, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :variant, null: false, foreign_key: { on_delete: :restrict }
      t.integer :quantity, null: false
      t.timestamps

      t.index %i[reservation_id variant_id], unique: true
      t.check_constraint "quantity > 0", name: "reservation_items_quantity_positive"
    end
  end
end
