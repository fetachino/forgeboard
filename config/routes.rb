Rails.application.routes.draw do
  root "home#index"
  get "methodology", to: "home#methodology", as: :methodology
  get "up" => "rails/health#show", as: :rails_health_check

  # Authentication
  resource :session, only: %i[new create destroy]
  resources :users, only: %i[new create]
  resources :passwords, param: :token, only: %i[new create edit update]

  # GitHub OAuth
  get "auth/github", to: "github_oauth#new", as: :github_oauth
  get "auth/github/callback", to: "github_oauth#create", as: :github_oauth_callback
  delete "auth/github", to: "github_oauth#destroy", as: :disconnect_github

  resource :profile, only: %i[show update], controller: "profiles"

  resources :workspaces, only: :show do
    get "settings", to: "workspace_settings#show", as: :settings
    patch "settings", to: "workspace_settings#update"
    post "settings/webhook-secret", to: "workspace_settings#regenerate_webhook_secret", as: :regenerate_webhook_secret

    resource :comparison, only: :show, controller: "comparisons"

    resources :repositories, only: %i[index new create show destroy] do
      get :status, on: :member
      post :refresh, on: :member
      resource :health, only: :show, controller: "health_assessments"
      resource :security_review, only: :show, controller: "security_reviews"
      resource :timeline, only: :show, controller: "timelines"
      resources :verification_runs, path: "reproducibility", only: %i[index create show] do
        get :status, on: :member
      end
    end
  end

  # GitHub webhooks (signature verified, CSRF exempt)
  post "webhooks/github", to: "webhooks/github#create", as: :github_webhook, defaults: { format: :json }

  mount ActionCable.server => "/cable"

  match "404", to: "errors#not_found", via: :all
  match "422", to: "errors#unprocessable_entity", via: :all
  match "500", to: "errors#internal_server_error", via: :all
end
