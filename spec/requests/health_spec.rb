require "rails_helper"

RSpec.describe "GET /api/health" do
  it "reports the app and the database as up" do
    get "/api/health"

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq("status" => "ok", "database" => "nope")
  end

  it "answers 503 when the database cannot be reached" do
    allow(ActiveRecord::Base.connection).to receive(:select_value)
      .and_raise(ActiveRecord::ConnectionNotEstablished)

    get "/api/health"

    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body).to eq("status" => "error", "database" => "unreachable")
  end
end
