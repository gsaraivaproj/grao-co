module Api
  # Changes to the visitor's own cart. Items are always looked up through the
  # current cart, so an item id from someone else's cart is just a 404.
  class CartItemsController < ApplicationController
    include CurrentCart

    before_action :require_json_body, only: %i[create update]

    def create
      variant = Variant.find(params.require(:variantId))
      quantity = quantity_param

      cart = current_cart!
      attempts = 0
      begin
        item = cart.items.find_or_initialize_by(variant:)
        item.quantity = item.quantity.to_i + quantity
        save_and_render(item)
      rescue ActiveRecord::RecordNotUnique
        # Two tabs added the same variant at once and the other insert won; add to its row.
        attempts += 1
        retry if attempts == 1
        raise
      end
    end

    def update
      item = find_item
      item.quantity = quantity_param
      save_and_render(item)
    end

    def destroy
      find_item.destroy!
      render_cart
    end

    private

    def find_item
      raise ActiveRecord::RecordNotFound.new(nil, "CartItem") unless current_cart

      current_cart.items.find(params[:id])
    end

    def quantity_param
      value = params.require(:quantity)
      quantity = value.is_a?(Integer) ? value : Integer(value.to_s, 10, exception: false)
      raise InvalidParameter, "quantity must be a positive integer" unless quantity&.positive?

      quantity
    end

    def save_and_render(item)
      if item.save
        render_cart
      else
        render_error :unprocessable_content, error_code(item), item.errors.full_messages.to_sentence
      end
    end

    def error_code(item)
      item.errors.of_kind?(:quantity, :insufficient_stock) ? "insufficient_stock" : "invalid_item"
    end

    def render_cart
      render json: { cart: CartSerializer.call(current_cart.reload) }
    end

    # Requiring a JSON body means a plain cross-site HTML form cannot change a
    # cart (browsers only send JSON cross-origin after a CORS preflight, which
    # this API never approves). SameSite=Lax on the cookie covers the rest.
    def require_json_body
      return if request.media_type == "application/json"

      render_error :unsupported_media_type, "unsupported_media_type", "Send the request body as application/json"
    end
  end
end
