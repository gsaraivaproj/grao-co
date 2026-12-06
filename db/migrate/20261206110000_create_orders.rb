class CreateOrders < ActiveRecord::Migration[8.1]
  def change
    create_table :orders do |t|
      # Every order holds its stock through exactly one reservation.
      t.references :reservation, null: false, index: { unique: true }, foreign_key: { on_delete: :restrict }
      # The cart it came from, emptied once the order is paid. Optional: carts are disposable.
      t.references :cart, foreign_key: { on_delete: :nullify }
      t.string :status, null: false, default: "pending"

      # Only what the buyer typed to get the coffee delivered.
      t.string :email, null: false
      t.string :shipping_name, null: false
      t.string :shipping_line1, null: false
      t.string :shipping_line2
      t.string :shipping_city, null: false
      t.string :shipping_postal_code, null: false
      t.string :shipping_country, null: false

      # Computed on the server from the variants at checkout, then frozen.
      t.integer :subtotal_cents, null: false
      t.integer :shipping_cents, null: false
      t.integer :total_cents, null: false
      t.string :currency, null: false, default: "eur"

      t.string :stripe_payment_intent_id
      t.timestamps

      t.index :stripe_payment_intent_id, unique: true
      t.check_constraint "status IN ('pending', 'awaiting_payment', 'paid', 'failed', 'expired', 'canceled', 'refunded')",
                         name: "orders_status_allowed"
      t.check_constraint "subtotal_cents > 0 AND shipping_cents >= 0", name: "orders_amounts_valid"
      t.check_constraint "total_cents = subtotal_cents + shipping_cents", name: "orders_total_adds_up"
      t.check_constraint "status = 'pending' OR stripe_payment_intent_id IS NOT NULL OR status IN ('canceled', 'expired')",
                         name: "orders_payment_states_have_intent"
    end
  end
end
