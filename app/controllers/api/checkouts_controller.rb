module Api
  # Starts paying for the visitor's own cart (from the signed cookie). The
  # client sends contact details only: lines, prices and the total all come
  # from the server.
  class CheckoutsController < ApplicationController
    include CurrentCart
    include JsonBody

    before_action :require_json_body

    def create
      result = Checkout.new(cart: current_cart, contact: contact_params).call
      render json: { order: OrderSerializer.call(result.order), payment: { clientSecret: result.client_secret } },
             status: :created
    rescue Checkout::EmptyCart => error
      render_error :unprocessable_content, "cart_empty", error.message
    rescue ActiveRecord::RecordInvalid => error
      render_error :unprocessable_content, "invalid_order", error.record.errors.full_messages.to_sentence
    rescue Reservation::InsufficientStock => error
      render_error :conflict, "insufficient_stock", sold_out_message(error.variant)
    rescue PaymentGateway::NotConfigured
      render_error :service_unavailable, "payments_not_configured", "Payments are not set up on this server"
    rescue PaymentGateway::Unavailable
      render_error :service_unavailable, "payments_unavailable", "We couldn't reach the payment provider. Please try again."
    end

    private

    def contact_params
      shipping = params.require(:shipping)
      raise InvalidParameter, "shipping must be an object" unless shipping.is_a?(ActionController::Parameters)

      {
        email: params.require(:email).to_s.strip,
        shipping_name: shipping[:name],
        shipping_line1: shipping[:line1],
        shipping_line2: shipping[:line2].presence,
        shipping_city: shipping[:city],
        shipping_postal_code: shipping[:postalCode],
        shipping_country: shipping[:country]
      }.transform_values { |value| value.is_a?(String) ? value.strip : value }
    end

    def sold_out_message(variant)
      line = "#{variant.product.name} (#{variant.grind.humanize}, #{variant.weight_grams} g)"
      if variant.stock.zero?
        "#{line} sold out while you were checking out"
      else
        "Only #{variant.stock} of #{line} left: lower the quantity in your cart"
      end
    end
  end
end
