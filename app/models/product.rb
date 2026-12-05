class Product < ApplicationRecord
  ROASTS = %w[light medium dark].freeze

  has_many :variants, -> { order(:weight_grams, :grind) }, dependent: :restrict_with_error, inverse_of: :product

  enum :roast, ROASTS.index_by(&:itself), prefix: true, validate: true

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: true, format: { with: /\A[a-z0-9]+(-[a-z0-9]+)*\z/ }
  validates :origin, presence: true
  validates :description, presence: true
  validates :tasting_notes, presence: true
end
