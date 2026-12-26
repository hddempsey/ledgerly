Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  resource :setup, only: %i[new create]
  get "setup", to: "setups#new"
  resource :session, only: %i[new create destroy]
  resources :spending_preferences, only: :create
  resources :account_groups, only: :create
  resources :transactions, only: :index
  resources :accounts, only: :index do
    post :refresh, on: :collection
  end
  resource :growth, only: %i[show update], controller: :growth
  resources :insight_runs, path: "insights", only: %i[index new create show destroy] do
    post :send_to_model, on: :member
  end
  resource :model_setting, path: "settings/model", only: %i[show update] do
    post :test_connection
  end

  namespace :plaid do
    resource :link_token, only: :create
    resource :exchange, only: :create
    resources :items, only: :destroy do
      post :update_link_token, on: :member
      post :complete_update, on: :member
    end
    post :webhook, to: "webhooks#create"
  end

  root "transactions#index"
end
