# Finds the visitor's cart from a signed cookie. A missing, expired or
# tampered cookie simply means "no cart yet": signed cookies fail closed, so a
# visitor can only ever reach the cart whose token the server gave them.
module CurrentCart
  extend ActiveSupport::Concern

  COOKIE = :grao_cart
  LIFETIME = 30.days

  included do
    include ActionController::Cookies
  end

  private

  def current_cart
    return @current_cart if defined?(@current_cart)

    token = cookies.signed[COOKIE]
    @current_cart = token.presence && Cart.find_by(token:)
  end

  # Creates the cart on the first write, so browsing never creates rows.
  def current_cart!
    current_cart || (@current_cart = Cart.create!).tap { |cart| remember_cart(cart) }
  end

  def remember_cart(cart)
    cookies.signed[COOKIE] = {
      value: cart.token,
      expires: LIFETIME.from_now,
      httponly: true,
      same_site: :lax,
      secure: Rails.env.production?
    }
  end
end
