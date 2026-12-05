# The order as its buyer sees it: what they typed, what they bought at the
# price they paid, and how it was paid (brand and last four only, copied from
# Stripe's events, so showing an order never calls Stripe). Internal ids and
# the PaymentIntent id stay out.
module OrderSerializer
  module_function

  def call(order)
    {
      token: order.public_token,
      status: order.status,
      email: order.email,
      shipping: {
        name: order.shipping_name,
        line1: order.shipping_line1,
        line2: order.shipping_line2,
        city: order.shipping_city,
        postalCode: order.shipping_postal_code,
        country: order.shipping_country
      },
      items: order.items.map { |item| item(item) },
      subtotalCents: order.subtotal_cents,
      shippingCents: order.shipping_cents,
      totalCents: order.total_cents,
      currency: order.currency,
      payment: payment(order),
      failureMessage: order.failure_message,
      # Until when the stock is held for an unpaid order; null once it is paid or over.
      reservedUntil: order.reservation.active? ? order.reservation.expires_at.iso8601 : nil,
      placedAt: order.created_at.iso8601,
      paidAt: order.paid_at&.iso8601
    }
  end

  def payment(order)
    return unless order.payment_method_last4

    { brand: order.payment_method_brand, last4: order.payment_method_last4 }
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
