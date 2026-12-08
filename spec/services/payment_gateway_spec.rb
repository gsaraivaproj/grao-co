require "rails_helper"

RSpec.describe PaymentGateway do
  describe "STRIPE_API_BASE (the load test's stand-in for Stripe)" do
    around do |example|
      previous = ENV["STRIPE_API_BASE"]
      example.run
    ensure
      ENV["STRIPE_API_BASE"] = previous
    end

    let(:order) { create(:order, :pending) }

    it "sends the requests to a local address when one is set" do
      ENV["STRIPE_API_BASE"] = "http://127.0.0.1:12111"
      stub_request(:post, "http://127.0.0.1:12111/v1/payment_intents")
        .to_return_json(status: 200, body: stripe_payment_intent(id: "pi_local"))

      expect(described_class.create_payment_intent(order).id).to eq("pi_local")
    end

    it "refuses any other host, so the secret key never leaves for somewhere unexpected" do
      ENV["STRIPE_API_BASE"] = "https://stripe.example.com"

      expect { described_class.create_payment_intent(order) }
        .to raise_error(PaymentGateway::NotConfigured, /loopback/)
      expect(a_request(:any, /example\.com/)).not_to have_been_made
    end

    it "talks to Stripe when it is not set" do
      ENV.delete("STRIPE_API_BASE")
      stub_create_payment_intent(id: "pi_real")

      expect(described_class.create_payment_intent(order).id).to eq("pi_real")
    end
  end

  describe ".client" do
    it "is built once and shared, so concurrent checkouts do not queue behind each other" do
      expect(described_class.client).to be(described_class.client)
    end

    it "is rebuilt when the secret key changes" do
      before = described_class.client
      ENV["STRIPE_SECRET_KEY"] = "sk_test_another_fake"

      expect(described_class.client).not_to be(before)
    end
  end
end
