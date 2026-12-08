require "rails_helper"

# The whole checkout, raced: every buyer has the last bag in their own cart and
# sends POST /api/checkout at the same moment, each from its own thread and
# database connection, through the full Rack stack (cookie, controller,
# Checkout, Reservation.take!, the Stripe call). spec/concurrency/
# stock_reservation_spec.rb races Reservation.take! alone; this proves the
# layers above it add no window where two buyers both get the bag.
RSpec.describe "Checkout under concurrency", concurrency: true do
  let(:last_bag) { create(:variant, stock: 1) }
  let(:contact) do
    { email: "ana@example.com",
      shipping: { name: "Ana Ribeiro", line1: "Rua das Flores 12", city: "Porto", postalCode: "4050-262", country: "PT" } }
  end

  before { stub_create_payment_intent }

  it "lets exactly one buyer reserve the last bag; the others get 409 and the stock never goes below zero" do
    # Below the test pool (RAILS_MAX_THREADS, 5) minus the spec's own connection,
    # so every buyer holds a connection when the gate opens instead of queueing.
    buyers = 4
    cookies = Array.new(buyers) { signed_cart_cookie(create(:cart_item, variant: last_bag).cart) }

    responses = in_parallel(buyers) { |index| post_checkout(cookies[index]) }

    expect(responses.map(&:status).tally).to eq(201 => 1, 409 => buyers - 1)
    expect(responses.reject { |response| response.status == 201 }.map { |response| JSON.parse(response.body).dig("error", "code") })
      .to all(eq("insufficient_stock"))
    expect(last_bag.reload.stock).to eq(0)
    expect(Order.sole).to have_attributes(status: "awaiting_payment")
    # The losers' transactions rolled back whole: no reservation, no held stock, no PaymentIntent.
    expect(Reservation.sole).to be_active
    expect(ReservationItem.where(variant: last_bag).sum(:quantity)).to eq(1)
    expect(a_request(:post, "#{StripeStubs::STRIPE_API}/payment_intents")).to have_been_made.once
  end

  private

  def post_checkout(cookie)
    env = Rack::MockRequest.env_for(
      "http://www.example.com/api/checkout",
      method: "POST", input: contact.to_json,
      "CONTENT_TYPE" => "application/json", "HTTP_ACCEPT" => "application/json", "HTTP_COOKIE" => cookie
    )
    Rack::MockResponse.new(*Rails.application.call(env))
  end

  # The Cookie header a browser holding this cart would send (see CartCookie).
  def signed_cart_cookie(cart)
    jar = ActionDispatch::Request.new(Rails.application.env_config.merge("HTTP_HOST" => "www.example.com")).cookie_jar
    jar.signed[CurrentCart::COOKIE] = cart.token
    "#{CurrentCart::COOKIE}=#{CGI.escape(jar[CurrentCart::COOKIE.to_s])}"
  end
end
