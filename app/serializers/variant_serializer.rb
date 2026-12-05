module VariantSerializer
  module_function

  def call(variant)
    {
      id: variant.id,
      sku: variant.sku,
      grind: variant.grind,
      weightGrams: variant.weight_grams,
      priceCents: variant.price_cents,
      stock: variant.stock,
      inStock: variant.in_stock?
    }
  end
end
