# The order as its buyer sees it. Amounts are the ones frozen at checkout.
module OrderSerializer
  module_function

  def call(order)
    {
      status: order.status,
      items: order.items.map { |item| item(item) },
      subtotalCents: order.subtotal_cents,
      shippingCents: order.shipping_cents,
      totalCents: order.total_cents,
      currency: order.currency
    }
  end

  def item(item)
    {
      productName: item.product_name,
      productSlug: item.product_slug,
      imageUrl: "/artwork/#{item.product_slug}.svg",
      sku: item.sku,
      grind: item.grind,
      weightGrams: item.weight_grams,
      unitPriceCents: item.unit_price_cents,
      quantity: item.quantity,
      lineTotalCents: item.line_total_cents
    }
  end
end
