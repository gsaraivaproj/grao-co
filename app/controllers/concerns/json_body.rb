# Requiring a JSON body means a plain cross-site HTML form cannot reach a write
# (browsers only send JSON cross-origin after a CORS preflight, which this API
# never approves). SameSite=Lax on the cart cookie covers the rest.
module JsonBody
  extend ActiveSupport::Concern

  private

  def require_json_body
    return if request.media_type == "application/json"

    render_error :unsupported_media_type, "unsupported_media_type", "Send the request body as application/json"
  end
end
