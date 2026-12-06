# The cart as the frontend shows it. Prices are read from the variants at the
# moment of the request; the cart itself stores only variant and quantity.
module CartSerializer
  module_function

  def call(cart)
    items = cart ? cart.items.includes(variant: :product).to_a : []

    {
      items: items.map { |item| item(item) },
      itemCount: items.sum(&:quantity),
      subtotalCents: items.sum(&:line_total_cents)
    }
  end

  def item(item)
    variant = item.variant
    {
      id: item.id,
      variantId: variant.id,
      sku: variant.sku,
      productName: variant.product.name,
      productSlug: variant.product.slug,
      imageUrl: ProductSerializer.image_url(variant.product),
      grind: variant.grind,
      weightGrams: variant.weight_grams,
      unitPriceCents: item.unit_price_cents,
      quantity: item.quantity,
      lineTotalCents: item.line_total_cents,
      stock: variant.stock,
      available: item.available?
    }
  end
end
