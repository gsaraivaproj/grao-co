require "rails_helper"

RSpec.describe "The built frontend" do
  let(:index) { Rails.root.join("tmp/spec-frontend-index.html") }

  before do
    File.write(index, %(<!doctype html><html><body><div id="root"></div></body></html>))
    allow(FrontendController).to receive(:index_path).and_return(index)
  end

  after { FileUtils.rm_f(index) }

  it "serves index.html at the root, re-checked on every visit" do
    get "/"

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("text/html")
    expect(response.body).to include(%(<div id="root">))
    expect(response.headers["Cache-Control"]).to eq("no-cache")
  end

  it "serves it for every page URL, so deep links and reloads reach the app's router" do
    %w[/checkout /products/huila-pitalito /orders/some-token /no/such/page].each do |path|
      get path

      expect(response).to have_http_status(:ok), path
      expect(response.body).to include(%(<div id="root">)), path
    end
  end

  it "answers a missing file with a 404, not the app" do
    get "/assets/index-missing.js"

    expect(response).to have_http_status(:not_found)
    expect(response.body).not_to include(%(<div id="root">))
  end

  it "keeps unknown API paths as JSON 404s" do
    get "/api/no-such-thing"

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("not_found")
  end

  it "says the frontend is not built when there is no index.html" do
    FileUtils.rm_f(index)

    get "/checkout"

    expect(response).to have_http_status(:not_found)
    expect(response.body).to include("not built")
  end
end
