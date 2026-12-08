require "rails_helper"

# ADR-0003: the logs keep no personal data. The checkout sends the buyer's
# email, name and address, and the order page's URL carries the token that
# opens it; none of them may reach the request log.
RSpec.describe "Request logging" do
  include ActiveJob::TestHelper

  it "logs a checkout without the buyer's email, name or address" do
    sign_in_cart(create(:cart_item).cart)
    stub_create_payment_intent(id: "pi_test_logged")
    contact = {
      email: "marta@example.test",
      shipping: { name: "Marta Fictícia", line1: "Travessa do Ensaio 99", city: "Lisboa", postalCode: "1100-999", country: "PT" }
    }

    log = capture_log(:info) { post "/api/checkout", params: contact.to_json, headers: json_headers }

    expect(response).to have_http_status(:created)
    expect(log).to include("POST \"/api/checkout\"", "[FILTERED]")
    expect(log).not_to include("marta@example.test", "Marta", "Travessa do Ensaio", "1100-999", "Lisboa")
  end

  it "logs the order lookup without the order's token" do
    order = create(:order)

    log = capture_log(:info) { get "/api/orders/#{order.public_token}" }

    expect(response).to have_http_status(:ok)
    expect(log).to include("GET \"/api/orders/[FILTERED]\"")
    expect(log).not_to include(order.public_token)
  end

  it "logs the order page's URL without the token" do
    log = capture_log(:info) { get "/orders/secret-token-123" }

    expect(log).to include("GET \"/orders/[FILTERED]\"")
    expect(log).not_to include("secret-token-123")
  end
end
