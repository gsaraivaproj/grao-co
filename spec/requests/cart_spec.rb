require "rails_helper"

RSpec.describe "Cart API" do
  let(:product) { create(:product, name: "Huila Pitalito") }
  let(:variant) { create(:variant, product:, sku: "HUI-WB-250", price_cents: 1450, stock: 5) }

  def add(variant_id, quantity)
    post "/api/cart/items", params: { variantId: variant_id, quantity: }.to_json, headers: json_headers
  end

  def cart_json
    response.parsed_body["cart"]
  end

  describe "GET /api/cart" do
    it "is empty for a new visitor and does not create a cart" do
      expect { get "/api/cart" }.not_to change(Cart, :count)

      expect(response).to have_http_status(:ok)
      expect(cart_json).to eq("items" => [], "itemCount" => 0, "subtotalCents" => 0)
      expect(response.cookies).not_to have_key("grao_cart")
    end

    it "returns the visitor's items with current prices and a subtotal" do
      cart = create(:cart)
      create(:cart_item, cart:, variant:, quantity: 2)
      sign_in_cart(cart)

      get "/api/cart"

      expect(cart_json["items"].sole).to include(
        "variantId" => variant.id, "sku" => "HUI-WB-250", "productName" => "Huila Pitalito",
        "productSlug" => "huila-pitalito", "unitPriceCents" => 1450, "quantity" => 2,
        "lineTotalCents" => 2900, "stock" => 5, "available" => true
      )
      expect(cart_json).to include("itemCount" => 2, "subtotalCents" => 2900)
      expect(response.parsed_body).to have_camel_case_keys
    end

    it "flags an item whose variant ran out after it was added" do
      cart = create(:cart)
      create(:cart_item, cart:, variant:, quantity: 2)
      sign_in_cart(cart)
      variant.update!(stock: 0)

      get "/api/cart"

      expect(cart_json["items"].sole).to include("stock" => 0, "available" => false)
    end

    it "treats a tampered cookie as no cart at all" do
      cart = create(:cart)
      create(:cart_item, cart:, variant:)
      cookies["grao_cart"] = cart.token # unsigned: what a visitor guessing tokens would send

      get "/api/cart"

      expect(cart_json["items"]).to eq([])
    end

    it "treats a signed cookie whose payload was edited as no cart" do
      victim = create(:cart)
      create(:cart_item, cart: victim, variant:)
      own = create(:cart)
      sign_in_cart(own)
      data, digest = cookies["grao_cart"].split("--")
      payload = Base64.strict_decode64(data)
      own_message = Base64.strict_encode64(own.token.to_json)
      expect(payload).to include(own_message)
      forged = Base64.strict_encode64(payload.sub(own_message, Base64.strict_encode64(victim.token.to_json)))
      cookies["grao_cart"] = "#{forged}--#{digest}"

      get "/api/cart"

      expect(cart_json["items"]).to eq([])
    end

    it "starts a new cart instead of reusing one when the cookie was tampered with" do
      victim = create(:cart)
      cookies["grao_cart"] = victim.token

      expect { add(variant.id, 1) }.to change(Cart, :count).by(1)
      expect(victim.items).to be_empty
    end
  end

  describe "POST /api/cart/items" do
    it "creates the cart on the first add and remembers it in a signed, HTTP-only cookie" do
      expect { add(variant.id, 2) }.to change(Cart, :count).by(1)

      expect(response).to have_http_status(:ok)
      expect(cart_json).to include("itemCount" => 2, "subtotalCents" => 2900)
      set_cookie = Array(response.headers["Set-Cookie"]).join("\n")
      expect(set_cookie).to include("grao_cart=").and include("httponly").and include("samesite=lax")
      expect(set_cookie).not_to include(Cart.last.token)

      get "/api/cart"
      expect(cart_json["itemCount"]).to eq(2)
    end

    it "adds to the existing line when the variant is already in the cart" do
      add(variant.id, 1)
      add(variant.id, 2)

      expect(cart_json["items"].sole["quantity"]).to eq(3)
    end

    it "ignores any price the client sends" do
      post "/api/cart/items", params: { variantId: variant.id, quantity: 1, priceCents: 1 }.to_json,
                              headers: json_headers

      expect(cart_json["subtotalCents"]).to eq(1450)
    end

    it "refuses more than the stock, counting what is already in the cart" do
      add(variant.id, 4)
      add(variant.id, 2)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body).to eq(
        "error" => { "code" => "insufficient_stock", "message" => "Quantity only 5 left" }
      )
      get "/api/cart"
      expect(cart_json["items"].sole["quantity"]).to eq(4)
    end

    it "refuses a variant that is sold out" do
      add(create(:variant, :sold_out).id, 1)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "message")).to eq("Quantity is sold out")
    end

    it "answers 404 for a variant that does not exist" do
      add(0, 1)

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body).to eq("error" => { "code" => "not_found", "message" => "Variant not found" })
    end

    it "rejects a quantity that is not a positive integer" do
      [ 0, -1, "two", 1.5 ].each do |quantity|
        add(variant.id, quantity)

        expect(response).to have_http_status(:bad_request), "quantity #{quantity.inspect}"
        expect(response.parsed_body.dig("error", "code")).to eq("invalid_parameter")
      end
    end

    it "rejects a request without a variant" do
      post "/api/cart/items", params: { quantity: 1 }.to_json, headers: json_headers

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body.dig("error", "message")).to eq("variantId is required")
    end

    it "rejects a form-encoded body, so a cross-site form cannot fill a cart" do
      post "/api/cart/items", params: { variantId: variant.id, quantity: 1 }

      expect(response).to have_http_status(:unsupported_media_type)
      expect(Cart.count).to eq(0)
    end
  end

  describe "PATCH /api/cart/items/:id" do
    let(:cart) { create(:cart) }
    let!(:item) { create(:cart_item, cart:, variant:, quantity: 1) }

    before { sign_in_cart(cart) }

    def update_quantity(id, quantity)
      patch "/api/cart/items/#{id}", params: { quantity: }.to_json, headers: json_headers
    end

    it "sets the quantity" do
      update_quantity(item.id, 3)

      expect(response).to have_http_status(:ok)
      expect(cart_json).to include("itemCount" => 3, "subtotalCents" => 4350)
    end

    it "refuses a quantity above the stock" do
      update_quantity(item.id, 6)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("insufficient_stock")
      expect(item.reload.quantity).to eq(1)
    end

    it "refuses an increase once the variant has run out" do
      variant.update!(stock: 1)

      update_quantity(item.id, 2)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "message")).to eq("Quantity only 1 left")
    end

    it "cannot touch an item in someone else's cart" do
      someone_else = create(:cart_item, variant:, quantity: 1)

      update_quantity(someone_else.id, 2)

      expect(response).to have_http_status(:not_found)
      expect(someone_else.reload.quantity).to eq(1)
    end
  end

  describe "DELETE /api/cart/items/:id" do
    it "removes the item and returns the cart" do
      cart = create(:cart)
      item = create(:cart_item, cart:, variant:)
      create(:cart_item, cart:, quantity: 1)
      sign_in_cart(cart)

      delete "/api/cart/items/#{item.id}"

      expect(response).to have_http_status(:ok)
      expect(cart_json["items"].size).to eq(1)
      expect(CartItem.exists?(item.id)).to be(false)
    end

    it "cannot remove an item from someone else's cart" do
      someone_else = create(:cart_item)
      sign_in_cart(create(:cart))

      delete "/api/cart/items/#{someone_else.id}"

      expect(response).to have_http_status(:not_found)
      expect(CartItem.exists?(someone_else.id)).to be(true)
    end

    it "answers 404 for a visitor without a cart" do
      delete "/api/cart/items/#{create(:cart_item).id}"

      expect(response).to have_http_status(:not_found)
    end
  end
end
