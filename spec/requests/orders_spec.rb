require "rails_helper"

RSpec.describe "Orders API" do
  let(:huila) { create(:product, name: "Huila Pitalito") }
  let(:variant) { create(:variant, product: huila, sku: "HUI-WB-250", price_cents: 1450) }
  let(:order) do
    create(:order, lines: { variant => 2 }, stripe_payment_intent_id: "pi_test_secret_lookup",
                   email: "ana@example.com", shipping_line2: "3.º esq.")
  end

  def order_json
    response.parsed_body["order"]
  end

  describe "GET /api/orders/:token" do
    it "returns the status, items and totals to whoever holds the token" do
      get "/api/orders/#{order.public_token}"

      expect(response).to have_http_status(:ok)
      expect(order_json).to include(
        "token" => order.public_token, "status" => "awaiting_payment", "email" => "ana@example.com",
        "subtotalCents" => 2900, "shippingCents" => 490, "totalCents" => 3390, "currency" => "eur",
        "payment" => nil, "paidAt" => nil, "reservedUntil" => order.reservation.expires_at.iso8601
      )
      expect(order_json["shipping"]).to eq(
        "name" => "Ana Ribeiro", "line1" => "Rua das Flores 12", "line2" => "3.º esq.", "city" => "Porto",
        "postalCode" => "4050-262", "country" => "PT"
      )
      expect(order_json["items"].sole).to include(
        "productName" => "Huila Pitalito", "sku" => "HUI-WB-250", "grind" => "whole_bean", "weightGrams" => 250,
        "unitPriceCents" => 1450, "quantity" => 2, "lineTotalCents" => 2900,
        "imageUrl" => "/artwork/huila-pitalito.svg"
      )
      expect(response.parsed_body).to have_camel_case_keys
    end

    it "shows how a paid order was paid, from the stored webhook facts, without calling Stripe" do
      process_stripe_event("charge.succeeded", payment_intent: order.stripe_payment_intent_id)
      process_stripe_event("payment_intent.succeeded", payment_intent: order.stripe_payment_intent_id)

      get "/api/orders/#{order.public_token}"

      expect(order_json).to include("status" => "paid", "payment" => { "brand" => "visa", "last4" => "4242" },
                                    "reservedUntil" => nil)
      expect(order_json["paidAt"]).to be_present
      expect(a_request(:any, /api\.stripe\.com/)).not_to have_been_made
    end

    it "keeps internal ids and the PaymentIntent out of the response" do
      get "/api/orders/#{order.public_token}"

      expect(response.body).not_to include("pi_test_secret_lookup", "reservation")
      expect(order_json.keys).not_to include("id", "cartId", "reservationId", "stripePaymentIntentId")
    end

    it "cannot be found by the order id" do
      get "/api/orders/#{order.id}"

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body).to eq("error" => { "code" => "not_found", "message" => "Order not found" })
    end

    it "cannot be found by the PaymentIntent id" do
      get "/api/orders/#{order.stripe_payment_intent_id}"

      expect(response).to have_http_status(:not_found)
    end

    it "cannot be found with a token that is almost right" do
      get "/api/orders/#{order.public_token.chop}"

      expect(response).to have_http_status(:not_found)
    end

    it "tells shared caches not to keep it" do
      get "/api/orders/#{order.public_token}"

      expect(response.headers["Cache-Control"]).to eq("private, no-store")
    end
  end

  it "gives every order its own long random token" do
    tokens = create_list(:order, 3).map(&:public_token)

    expect(tokens.uniq.size).to eq(3)
    expect(tokens).to all(match(/\A[1-9A-HJ-NP-Za-km-z]{32}\z/))
  end
end
