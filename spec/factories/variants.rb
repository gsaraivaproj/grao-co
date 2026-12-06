FactoryBot.define do
  factory :variant do
    product
    sequence(:sku) { |n| "TEST-#{n}" }
    grind { "whole_bean" }
    weight_grams { 250 }
    price_cents { 1450 }
    stock { 20 }

    trait :sold_out do
      stock { 0 }
    end
  end
end
