require "rails_helper"

RSpec.describe "Checkout API" do
  let(:huila) { create(:product, name: "Huila Pitalito") }
  let(:whole_bean) { create(:variant, product: huila, grind: "whole_bean", price_cents: 1450, stock: 5) }
  let(:kilo) { create(:variant, product: huila, grind: "filter", weight_grams: 1000, price_cents: 4900, stock: 2) }
  let(:cart) { create(:cart) }

  let(:contact) do
    {
      email: "ana@example.com",
      shipping: { name: "Ana Ribeiro", line1: "Rua das Flores 12", line2: "", city: "Porto",
                  postalCode: "4050-262", country: "PT" }
    }
  end

  before do
    create(:cart_item, cart:, variant: whole_bean, quantity: 2)
    create(:cart_item, cart:, variant: kilo, quantity: 1)
    sign_in_cart(cart)
  end

  def checkout(body = contact)
    post "/api/checkout", params: body.to_json, headers: json_headers
  end

  describe "POST /api/checkout" do
    it "creates an order awaiting payment, priced on the server, and returns the client secret" do
      stub_create_payment_intent(id: "pi_test_1")

      expect { checkout }.to change(Order, :count).by(1)

      expect(response).to have_http_status(:created)
      body = response.parsed_body
      expect(body["payment"]).to eq("clientSecret" => "pi_test_1_secret_test")
      expect(body["order"]).to include(
        "token" => Order.last.public_token, "status" => "awaiting_payment", "subtotalCents" => 7800, "shippingCents" => 490,
        "totalCents" => 8290, "currency" => "eur"
      )
      expect(body["order"]["items"].map { |item| item.slice("sku", "quantity", "lineTotalCents") }).to eq(
        [ { "sku" => whole_bean.sku, "quantity" => 2, "lineTotalCents" => 2900 },
          { "sku" => kilo.sku, "quantity" => 1, "lineTotalCents" => 4900 } ]
      )
      expect(body).to have_camel_case_keys
      expect(Order.last).to have_attributes(stripe_payment_intent_id: "pi_test_1", shipping_line2: nil, cart:)
    end

    it "asks Stripe for the server's total, keyed by the order's random token (ids repeat across databases)" do
      stub_create_payment_intent

      checkout

      order = Order.last
      expect(
        a_request(:post, "https://api.stripe.com/v1/payment_intents")
          .with(body: hash_including("amount" => "8290", "currency" => "eur", "metadata" => { "order_id" => order.id.to_s }),
                headers: { "Idempotency-Key" => "order-#{order.public_token}-payment-intent" })
      ).to have_been_made.once
    end

    it "leaves the payment methods to the Stripe Dashboard (current API versions refuse payment_method_types)" do
      stub_create_payment_intent

      checkout

      expect(
        a_request(:post, "https://api.stripe.com/v1/payment_intents")
          .with(body: hash_including("automatic_payment_methods" => { "enabled" => "true" }))
          .with { |request| !request.body.include?("payment_method_types") }
      ).to have_been_made.once
    end

    it "ignores any amount or price the client sends" do
      stub_create_payment_intent

      checkout(contact.merge(totalCents: 1, amount: 1, items: [ { variantId: kilo.id, priceCents: 1 } ]))

      expect(response.parsed_body.dig("order", "totalCents")).to eq(8290)
      expect(a_request(:post, %r{/v1/payment_intents}).with(body: hash_including("amount" => "8290"))).to have_been_made
    end

    it "holds the stock for the order" do
      stub_create_payment_intent

      checkout

      expect([ whole_bean.reload.stock, kilo.reload.stock ]).to eq([ 3, 1 ])
      expect(Order.last.reservation).to be_active
    end

    it "retries a Stripe hiccup with the same idempotency key, so one order gets one PaymentIntent" do
      stub_request(:post, "https://api.stripe.com/v1/payment_intents")
        .to_return_json({ status: 500, body: { error: { type: "api_error", message: "boom" } } },
                        { status: 200, body: stripe_payment_intent(id: "pi_retried") })

      checkout

      expect(response).to have_http_status(:created)
      expect(
        a_request(:post, "https://api.stripe.com/v1/payment_intents")
          .with(headers: { "Idempotency-Key" => "order-#{Order.last.public_token}-payment-intent" })
      ).to have_been_made.twice
      expect(Order.last.stripe_payment_intent_id).to eq("pi_retried")
    end

    it "cancels the order and gives the stock back when Stripe stays down" do
      stub_stripe_down(:post, "/payment_intents")

      checkout

      expect(response).to have_http_status(:service_unavailable)
      expect(response.parsed_body.dig("error", "code")).to eq("payments_unavailable")
      expect(Order.last.status).to eq("canceled")
      expect([ whole_bean.reload.stock, kilo.reload.stock ]).to eq([ 5, 2 ])
    end

    it "takes nothing and names the line when stock ran out since it was added to the cart" do
      kilo.update!(stock: 0)

      expect { checkout }.not_to change(Order, :count)

      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body).to eq(
        "error" => { "code" => "insufficient_stock",
                     "message" => "Huila Pitalito (Filter, 1000 g) sold out while you were checking out" }
      )
      expect(whole_bean.reload.stock).to eq(5)
      expect(Reservation.count).to eq(0)
    end

    it "says how many are left when there are fewer than the cart wants" do
      whole_bean.update!(stock: 1)

      checkout

      expect(response.parsed_body.dig("error", "message"))
        .to eq("Only 1 of Huila Pitalito (Whole bean, 250 g) left: lower the quantity in your cart")
    end

    it "refuses invalid contact details without holding any stock" do
      checkout(contact.merge(email: "nope", shipping: contact[:shipping].merge(country: "US")))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to eq(
        "code" => "invalid_order",
        "message" => "Email is invalid and Shipping country is not a country we ship to"
      )
      expect(whole_bean.reload.stock).to eq(5)
      expect(Reservation.count).to eq(0)
    end

    it "requires the shipping details" do
      checkout(email: "ana@example.com")

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body.dig("error", "message")).to eq("shipping is required")
    end

    it "refuses an empty cart" do
      cart.items.delete_all

      checkout

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("cart_empty")
    end

    it "refuses a visitor without a cart" do
      cookies.delete("grao_cart")

      checkout

      expect(response.parsed_body.dig("error", "code")).to eq("cart_empty")
    end

    it "answers that payments are not configured when there is no Stripe key, holding nothing" do
      without_stripe_keys { checkout }

      expect(response).to have_http_status(:service_unavailable)
      expect(response.parsed_body.dig("error", "code")).to eq("payments_not_configured")
      expect(whole_bean.reload.stock).to eq(5)
    end

    it "rejects a form-encoded body, so a cross-site form cannot start a checkout" do
      post "/api/checkout", params: contact

      expect(response).to have_http_status(:unsupported_media_type)
      expect(Order.count).to eq(0)
    end
  end

  describe "changing an order from outside" do
    it "has no endpoint that cancels, edits or deletes an order" do
      order = create(:order)

      [ [ :delete, "/api/orders/#{order.id}" ], [ :patch, "/api/orders/#{order.id}" ],
        [ :post, "/api/orders/#{order.id}/cancel" ], [ :delete, "/api/checkout" ],
        [ :patch, "/api/checkout" ] ].each do |method, path|
        public_send(method, path, params: { status: "canceled" }.to_json, headers: json_headers)

        expect(response).to have_http_status(:not_found), "#{method.upcase} #{path}"
      end
      expect(order.reload.status).to eq("awaiting_payment")
    end
  end
end
