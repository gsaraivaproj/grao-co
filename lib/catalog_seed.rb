# Loads the catalog from a YAML file (db/seeds/catalog.yml). Safe to run more
# than once: products are matched by slug and variants by SKU, so a rerun
# updates names, descriptions and prices without duplicating anything. Stock is
# only set when a variant is first created, so a rerun never refills sold-out bags.
class CatalogSeed
  GRIND_CODES = { "whole_bean" => "WB", "filter" => "FL", "espresso" => "ES" }.freeze
  DEFAULT_STOCK = { 250 => 40, 1000 => 12 }.freeze

  def initialize(path = Rails.root.join("db/seeds/catalog.yml"))
    @catalog = YAML.load_file(path)
  end

  def call
    ActiveRecord::Base.transaction do
      @catalog.each { |coffee| seed_coffee(coffee) }
    end
  end

  # { sku => the stock a new variant starts with }, for every bag in the
  # catalog. The demo reset (DemoReset) puts the shelves back to these.
  def starting_stock
    @catalog.each_with_object({}) do |coffee, stock|
      each_variant(coffee) { |sku, _grind, weight_grams, _price_cents| stock[sku] = initial_stock(coffee, weight_grams) }
    end
  end

  private

  def each_variant(coffee)
    coffee.fetch("price_cents").each do |weight_grams, price_cents|
      GRIND_CODES.each do |grind, grind_code|
        yield "#{coffee.fetch("sku_code")}-#{grind_code}-#{weight_grams}", grind, weight_grams, price_cents
      end
    end
  end

  def initial_stock(coffee, weight_grams)
    coffee.dig("stock", weight_grams) || DEFAULT_STOCK.fetch(weight_grams)
  end

  def seed_coffee(coffee)
    product = Product.find_or_initialize_by(slug: coffee.fetch("slug"))
    product.update!(coffee.slice("name", "origin", "roast", "tasting_notes", "description"))

    each_variant(coffee) do |sku, grind, weight_grams, price_cents|
      variant = product.variants.find_or_initialize_by(sku:)
      variant.stock = initial_stock(coffee, weight_grams) if variant.new_record?
      variant.update!(grind:, weight_grams:, price_cents:)
    end
  end
end
