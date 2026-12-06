module Api
  class CartsController < ApplicationController
    include CurrentCart

    def show
      render json: { cart: CartSerializer.call(current_cart) }
    end
  end
end
