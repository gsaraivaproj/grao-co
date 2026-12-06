class Product < ApplicationRecord
  ROASTS = %w[light medium dark].freeze

  has_many :variants, -> { order(:weight_grams, :grind) }, dependent: :restrict_with_error, inverse_of: :product

  enum :roast, ROASTS.index_by(&:itself), prefix: true, validate: true

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: true, format: { with: /\A[a-z0-9]+(-[a-z0-9]+)*\z/ }
  validates :origin, presence: true
  validates :description, presence: true
  validates :tasting_notes, presence: true

  # Adds price_from_cents (cheapest variant) and in_stock (any variant left)
  # to each row with one grouped query, so a list never loads every variant.
  scope :with_variant_summary, lambda {
    left_joins(:variants)
      .group(:id)
      .select("products.*",
              "MIN(variants.price_cents) AS price_from_cents",
              "COALESCE(BOOL_OR(variants.stock > 0), false) AS in_stock")
  }
end
