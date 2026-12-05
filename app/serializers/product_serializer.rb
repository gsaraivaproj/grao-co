# JSON for products. Keys are camelCase across the whole API, because the
# only consumer is JavaScript.
module ProductSerializer
  module_function

  # For lists. Expects a product loaded with Product.with_variant_summary,
  # so the lowest price and availability come from the same query.
  def summary(product)
    {
      id: product.id,
      slug: product.slug,
      name: product.name,
      origin: product.origin,
      roast: product.roast,
      tastingNotes: product.tasting_notes,
      imageUrl: image_url(product),
      priceFromCents: product.price_from_cents,
      inStock: product.in_stock
    }
  end

  # For the product page. Expects variants to be preloaded.
  def detail(product)
    {
      id: product.id,
      slug: product.slug,
      name: product.name,
      origin: product.origin,
      roast: product.roast,
      tastingNotes: product.tasting_notes,
      description: product.description,
      imageUrl: image_url(product),
      variants: product.variants.map { |variant| VariantSerializer.call(variant) }
    }
  end

  def image_url(product)
    "/artwork/#{product.slug}.svg"
  end
end
