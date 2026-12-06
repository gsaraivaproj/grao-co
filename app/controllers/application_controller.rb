class ApplicationController < ActionController::API
  # Raised by controllers for a query parameter they cannot use.
  class InvalidParameter < StandardError; end

  rescue_from ActiveRecord::RecordNotFound do |error|
    render_error :not_found, "not_found", "#{error.model || "Record"} not found"
  end

  rescue_from InvalidParameter do |error|
    render_error :bad_request, "invalid_parameter", error.message
  end

  rescue_from ActionController::ParameterMissing do |error|
    render_error :bad_request, "invalid_parameter", "#{error.param} is required"
  end

  # Every error the API returns has this shape, so the frontend handles them in one place.
  def render_error(status, code, message)
    render json: { error: { code:, message: } }, status:
  end
end
