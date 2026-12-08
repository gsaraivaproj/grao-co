# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
#
# `shipping` is the buyer's name and address from the checkout (ADR-0003: the
# logs keep no personal data); `token` covers the cart and order tokens, and
# `frontend_path` the page URL the frontend route receives (config/routes.rb),
# which is the order page's URL, token included, for /orders/<token>.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc, :shipping, :frontend_path
]

# The order page's token is in its URL (/orders/<token>, /api/orders/<token>)
# and is the only key to the buyer's name and address, so the request log's
# "Started GET" line gets the path with the token filtered, like the
# parameters below it.
module FilterOrderTokenFromPath
  ORDER_PATH = %r{\A(/api)?/orders/[^/?]+}

  def filtered_path
    super.sub(ORDER_PATH, '\\1/orders/[FILTERED]')
  end
end
ActionDispatch::Request.prepend(FilterOrderTokenFromPath)
