module CartCookie
  # The signed cookie the API would set for this cart, built with the app's own
  # key generator so request specs can arrive "as" an existing visitor.
  def sign_in_cart(cart)
    jar = ActionDispatch::Request.new(Rails.application.env_config.merge("HTTP_HOST" => "www.example.com")).cookie_jar
    jar.signed[CurrentCart::COOKIE] = cart.token
    cookies[CurrentCart::COOKIE.to_s] = jar[CurrentCart::COOKIE.to_s]
  end

  def json_headers
    { "CONTENT_TYPE" => "application/json", "ACCEPT" => "application/json" }
  end
end

RSpec.configure do |config|
  config.include CartCookie, type: :request
end
