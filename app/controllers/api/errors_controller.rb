module Api
  # Answers unknown /api paths with the JSON error shape instead of an HTML page.
  class ErrorsController < ApplicationController
    def not_found
      render_error :not_found, "not_found", "No API endpoint at #{request.path}"
    end
  end
end
