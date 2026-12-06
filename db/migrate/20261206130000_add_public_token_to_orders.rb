class AddPublicTokenToOrders < ActiveRecord::Migration[8.1]
  # The order page's only key: a random 32-character token, never the id or
  # the PaymentIntent id, both of which are guessable or visible elsewhere.
  def up
    add_column :orders, :public_token, :string
    execute <<~SQL
      UPDATE orders SET public_token = md5(random()::text || clock_timestamp()::text) WHERE public_token IS NULL
    SQL
    change_column_null :orders, :public_token, false
    add_index :orders, :public_token, unique: true
  end

  def down
    remove_column :orders, :public_token
  end
end
