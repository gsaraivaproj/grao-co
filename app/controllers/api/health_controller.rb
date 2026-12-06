module Api
  # Liveness plus a database round trip, so the frontend (and Fly's health
  # check later) can tell "the process is up" from "the app can serve data".
  class HealthController < ApplicationController
    def show
      ActiveRecord::Base.connection.select_value("SELECT 1")
      render json: { status: "ok", database: "ok" }
    rescue ActiveRecord::ActiveRecordError
      render json: { status: "error", database: "unreachable" }, status: :service_unavailable
    end
  end
end
