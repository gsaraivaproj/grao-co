Rails.application.routes.draw do
  namespace :api do
    get "health", to: "health#show"
    resources :products, only: %i[index show]

    resource :cart, only: :show do
      resources :items, only: %i[create update destroy], controller: "cart_items"
    end

    # Orders are created here and only change state through Stripe's webhooks
    # and the expiry sweep: there is no endpoint that cancels or edits one.
    resource :checkout, only: :create

    # Anything else under /api answers with a JSON 404, never an HTML page.
    match "*path", to: "errors#not_found", via: :all
  end

  # Process liveness for the load balancer; does not touch the database.
  get "up" => "rails/health#show", as: :rails_health_check
end
