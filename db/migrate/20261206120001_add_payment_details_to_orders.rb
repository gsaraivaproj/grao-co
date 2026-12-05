class AddPaymentDetailsToOrders < ActiveRecord::Migration[8.1]
  def change
    change_table :orders, bulk: true do |t|
      # Copied from Stripe's events so an order page never has to call Stripe.
      # Brand and last four digits only: the card number never reaches this app.
      t.string :payment_method_brand
      t.string :payment_method_last4
      t.string :failure_message
      t.datetime :paid_at
      t.datetime :refunded_at

      t.check_constraint "payment_method_last4 ~ '^[0-9]{4}$'", name: "orders_last4_is_four_digits"
    end
  end
end
