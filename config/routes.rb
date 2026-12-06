Rails.application.routes.draw do
  namespace :api do
    get "health", to: "health#show"
  end

  # Process liveness for the load balancer; does not touch the database.
  get "up" => "rails/health#show", as: :rails_health_check
end
