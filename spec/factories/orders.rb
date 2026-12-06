FactoryBot.define do
  # An order as Checkout leaves it: lines priced from their variants, the
  # stock held by a real reservation, and a PaymentIntent waiting for the card.
  factory :order do
    transient do
      lines { { create(:variant) => 1 } }
    end

    status { "awaiting_payment" }
    sequence(:stripe_payment_intent_id) { |n| "pi_test_#{n}" }
    email { "ana@example.com" }
    shipping_name { "Ana Ribeiro" }
    shipping_line1 { "Rua das Flores 12" }
    shipping_city { "Porto" }
    shipping_postal_code { "4050-262" }
    shipping_country { "PT" }
    currency { "eur" }
    shipping_cents { Order::SHIPPING_CENTS }

    reservation { Reservation.take!(lines.to_h { |variant, quantity| [ variant.id, quantity ] }) }
    items { lines.map { |variant, quantity| build(:order_item, variant:, quantity:, order: instance) } }
    subtotal_cents { lines.sum { |variant, quantity| variant.price_cents * quantity } }
    total_cents { subtotal_cents + shipping_cents }

    trait :pending do
      status { "pending" }
      stripe_payment_intent_id { nil }
    end

    trait :expiring do
      reservation do
        Reservation.take!(lines.to_h { |variant, quantity| [ variant.id, quantity ] }, ttl: 1.minute)
      end
    end
  end

  factory :order_item do
    order
    variant
    quantity { 1 }
  end
end
