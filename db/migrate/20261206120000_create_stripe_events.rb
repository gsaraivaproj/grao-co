class CreateStripeEvents < ActiveRecord::Migration[8.1]
  def change
    # One row per Stripe event id: a redelivery finds its row and does nothing.
    # Only the facts the shop acts on are kept, never the raw payload, which
    # carries billing details the shop has no use for.
    create_table :stripe_events do |t|
      t.string :stripe_id, null: false
      t.string :event_type, null: false
      t.string :payment_intent_id
      t.jsonb :facts, null: false, default: {}
      t.datetime :processed_at
      # What processing did: applied, stale, unknown_order, ignored.
      t.string :outcome
      t.timestamps

      t.index :stripe_id, unique: true
      t.index :payment_intent_id
    end
  end
end
