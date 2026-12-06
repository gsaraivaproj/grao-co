FactoryBot.define do
  factory :product do
    sequence(:name) { |n| "Test Estate Lot #{n}" }
    slug { name.parameterize }
    origin { "Colombia" }
    roast { "medium" }
    tasting_notes { [ "milk chocolate", "red apple" ] }
    description { "Washed caturra from a single farm, roasted for balance." }

    trait :with_variants do
      after(:create) do |product|
        Variant::WEIGHTS_GRAMS.each do |weight|
          Variant::GRINDS.each do |grind|
            create(:variant, product:, grind:, weight_grams: weight)
          end
        end
      end
    end
  end
end
