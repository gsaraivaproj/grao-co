class CreateReservations < ActiveRecord::Migration[8.1]
  def change
    # Stock held for one checkout. It ends exactly one way: released (the stock
    # goes back) or committed (the order was paid and the stock is gone for good).
    create_table :reservations do |t|
      t.datetime :expires_at, null: false
      t.datetime :released_at
      t.datetime :committed_at
      t.timestamps

      # The sweep's query: active reservations past their expiry.
      t.index :expires_at, where: "released_at IS NULL AND committed_at IS NULL",
                           name: "index_reservations_active_on_expires_at"
      t.check_constraint "released_at IS NULL OR committed_at IS NULL", name: "reservations_end_once"
    end
  end
end
