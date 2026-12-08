class CreateDemoResets < ActiveRecord::Migration[8.1]
  # One row per daily reset of the public demo: when it ran and what it
  # removed. The latest row is how the reset knows whether a day has passed.
  def change
    create_table :demo_resets do |t|
      t.datetime :ran_at, null: false
      t.jsonb :counts, null: false, default: {}
      t.timestamps
    end
    add_index :demo_resets, :ran_at
  end
end
