require "rails_helper"

RSpec.describe "Rate limits" do
  def checkout(headers: {})
    post "/api/checkout", params: { email: "ana@example.com", shipping: {} }.to_json, headers: json_headers.merge(headers)
  end

  it "answers the eleventh checkout in ten minutes with 429, in the API's error shape" do
    10.times { checkout }
    expect(response).to have_http_status(:bad_request) # refused, but it counted

    checkout

    expect(response).to have_http_status(:too_many_requests)
    expect(response.parsed_body["error"]).to include("code" => "rate_limited")
    expect(response.parsed_body.dig("error", "message")).to match(/\AToo many requests. Please wait \d+ seconds? and try again.\z/)
    expect(response.headers["Retry-After"].to_i).to be_between(1, 600)
  end

  it "lets checkouts through again once the period is over" do
    11.times { checkout }
    expect(response).to have_http_status(:too_many_requests)

    travel 10.minutes do
      checkout
    end

    expect(response).to have_http_status(:bad_request)
  end

  it "limits order lookups to 60 a minute, which the order page's polling stays well inside" do
    60.times { get "/api/orders/no-such-token" }
    expect(response).to have_http_status(:not_found)

    get "/api/orders/no-such-token"

    expect(response).to have_http_status(:too_many_requests)
  end

  it "limits cart writes to 60 a minute" do
    variant = create(:variant, stock: 100)
    body = { variantId: variant.id, quantity: 1 }.to_json

    60.times { post "/api/cart/items", params: body, headers: json_headers }
    expect(response).to have_http_status(:ok)

    post "/api/cart/items", params: body, headers: json_headers

    expect(response).to have_http_status(:too_many_requests)
  end

  it "counts each client on its own" do
    11.times { checkout }
    expect(response).to have_http_status(:too_many_requests)

    checkout(headers: { "REMOTE_ADDR" => "198.51.100.7" })

    expect(response).to have_http_status(:bad_request)
  end

  it "never limits Stripe's webhooks or the health checks, nor counts them against the client" do
    610.times { post "/api/stripe/webhooks", params: "{}", headers: { "CONTENT_TYPE" => "application/json" } }
    610.times { get "/api/health" }
    expect(response).to have_http_status(:ok)

    get "/api/products"

    expect(response).to have_http_status(:ok)
  end

  it "limits everything else under /api to 600 requests in five minutes" do
    600.times { get "/api/nothing-here" }
    expect(response).to have_http_status(:not_found)

    get "/api/products"

    expect(response).to have_http_status(:too_many_requests)
  end

  describe "the client's address" do
    let(:request) { Rack::Attack::Request.new(Rack::MockRequest.env_for("/api/cart", "REMOTE_ADDR" => "10.0.0.1", "HTTP_FLY_CLIENT_IP" => "203.0.113.9")) }

    it "comes from Fly's proxy header on Fly.io" do
      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with("FLY_APP_NAME").and_return("grao-co")

      expect(Rack::Attack.client_ip(request)).to eq("203.0.113.9")
    end

    it "ignores that header anywhere else, where a client could forge it" do
      expect(Rack::Attack.client_ip(request)).to eq("10.0.0.1")
    end
  end
end
