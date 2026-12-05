module Api
  # Read-only. An order is found by its public token and nothing else: not by
  # id, not by PaymentIntent id. Whoever has the link (the buyer, sent there
  # after paying) sees the order; nobody can change it from here.
  class OrdersController < ApplicationController
    def show
      order = Order.includes(:items, :reservation).find_by(public_token: params[:token].to_s)
      return render_error(:not_found, "not_found", "Order not found") unless order

      # Personal details: no shared cache may keep a copy.
      response.headers["Cache-Control"] = "private, no-store"
      render json: { order: OrderSerializer.call(order) }
    end
  end
end
