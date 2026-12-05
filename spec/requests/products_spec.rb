require "rails_helper"

RSpec.describe "Catalog API" do
  describe "GET /api/products" do
    it "lists products by name with their lowest price and availability" do
      huila = create(:product, name: "Huila Pitalito", roast: "medium")
      create(:variant, product: huila, weight_grams: 250, price_cents: 1450)
      create(:variant, product: huila, weight_grams: 1000, price_cents: 4900)
      sold_out = create(:product, name: "Boquete Geisha", roast: "light")
      create(:variant, :sold_out, product: sold_out)

      get "/api/products"

      expect(response).to have_http_status(:ok)
      products = response.parsed_body["products"]
      expect(products.pluck("name")).to eq([ "Boquete Geisha", "Huila Pitalito" ])
      expect(products.last).to include(
        "slug" => "huila-pitalito",
        "roast" => "medium",
        "imageUrl" => "/artwork/huila-pitalito.svg",
        "priceFromCents" => 1450,
        "inStock" => true
      )
      expect(products.first["inStock"]).to be(false)
    end

    it "uses camelCase keys throughout" do
      create(:product, :with_variants)

      get "/api/products"

      expect(response.parsed_body).to have_camel_case_keys
    end

    it "filters by roast and by origin" do
      create(:product, name: "Sumatra Gayo", roast: "dark", origin: "Indonesia")
      create(:product, name: "Chiapas Altura", roast: "dark", origin: "Mexico")
      create(:product, name: "Huila Pitalito", roast: "medium", origin: "Colombia")

      get "/api/products", params: { roast: "dark" }
      expect(response.parsed_body["products"].pluck("name")).to eq([ "Chiapas Altura", "Sumatra Gayo" ])

      get "/api/products", params: { roast: "dark", origin: "Mexico" }
      expect(response.parsed_body["products"].pluck("name")).to eq([ "Chiapas Altura" ])
      expect(response.parsed_body.dig("meta", "totalCount")).to eq(1)
    end

    it "paginates and reports the totals" do
      create_list(:product, 5)

      get "/api/products", params: { page: 2, per_page: 2 }

      expect(response.parsed_body["products"].size).to eq(2)
      expect(response.parsed_body["meta"]).to eq(
        "page" => 2, "perPage" => 2, "totalCount" => 5, "totalPages" => 3
      )
    end

    it "caps the page size" do
      get "/api/products", params: { per_page: 1000 }

      expect(response.parsed_body.dig("meta", "perPage")).to eq(48)
    end

    it "rejects an unknown roast" do
      get "/api/products", params: { roast: "burnt" }

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body).to eq(
        "error" => { "code" => "invalid_parameter", "message" => "roast must be one of: light, medium, dark" }
      )
    end

    it "rejects a page that is not a positive integer" do
      get "/api/products", params: { page: "0" }

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_parameter")
    end

    it "runs the same number of queries for 2 products as for 10" do
      create_list(:product, 2, :with_variants)
      few = count_queries { get "/api/products" }

      create_list(:product, 8, :with_variants)
      many = count_queries { get "/api/products" }

      expect(many).to eq(few)
      expect(response.parsed_body["products"].size).to eq(10)
    end
  end

  describe "GET /api/products/:slug" do
    it "returns the product with every variant" do
      product = create(:product, :with_variants, name: "Huila Pitalito")

      get "/api/products/huila-pitalito"

      expect(response).to have_http_status(:ok)
      body = response.parsed_body["product"]
      expect(body).to include("name" => "Huila Pitalito", "description" => product.description)
      expect(body["variants"].size).to eq(6)
      expect(body["variants"].first.keys).to contain_exactly(
        "id", "sku", "grind", "weightGrams", "priceCents", "stock", "inStock"
      )
      expect(response.parsed_body).to have_camel_case_keys
    end

    it "loads the product and its variants in two queries" do
      create(:product, :with_variants, name: "Huila Pitalito")

      expect(count_queries { get "/api/products/huila-pitalito" }).to eq(2)
    end

    it "answers 404 as JSON for an unknown product" do
      get "/api/products/not-a-coffee"

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body).to eq("error" => { "code" => "not_found", "message" => "Product not found" })
    end
  end

  describe "an unknown API path" do
    it "answers 404 as JSON" do
      get "/api/nothing-here"

      expect(response).to have_http_status(:not_found)
      expect(response.media_type).to eq("application/json")
      expect(response.parsed_body.dig("error", "code")).to eq("not_found")
    end
  end
end
