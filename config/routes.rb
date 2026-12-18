Rails.application.routes.draw do
  # From `bin/rails generate authentication` (see the domain-model phase README) -
  # SessionsController/PasswordsController and their views aren't part of this
  # deliverable, only the routes needed for Authentication#require_authentication
  # (new_session_path) to resolve.
  resource :session, only: [ :new, :create, :destroy ]
  resource :registration, only: [ :new, :create ]
  resources :passwords, param: :token, only: [ :new, :create, :edit, :update ]
  resource :user_deletion, only: [ :new, :create ]
  get "privacy", to: "pages#privacy", as: :privacy

  root "pages#home"
  get "map", to: "events#map", as: :map

  resources :events, only: [ :index, :show, :new, :create, :edit, :update ] do
    member do
      get :candidates
      post :auto_assign
      post :assign_candidate
      post :unassign
      post :complete
    end
    resources :hosts, only: [ :create, :update, :destroy ], module: :events
    resources :photos, only: [ :create, :destroy ], module: :events
    resources :checklist_items, only: :update, module: :events
  end
  # An event link from outside the app's current organization (push
  # notifications, emails) - see EventLinksController.
  get "events/:id/open", to: "event_links#show", as: :open_event

  resource :settings, only: [ :edit, :update ]
  post "settings/reset", to: "settings#reset", as: :reset_settings

  resources :liaisons
  resource :account, only: [ :update ]
  resources :accounts, only: [ :new, :create ]
  resources :account_users, only: [ :index, :create, :update, :destroy ]
  resource :google_calendar_connection, only: [ :new, :update, :destroy ] do
    get :calendars
    post :sync
  end
  # Register this exact path as an authorized redirect URI in Google Cloud.
  get "google_calendar/callback", to: "google_calendar_connections#callback", as: :google_calendar_callback
  resources :event_types, only: [ :create, :update, :destroy ]
  resources :material_items, only: [ :create, :update, :destroy ]
  resources :account_switches, only: [ :create ], param: :account_id
  get "dashboard", to: "dashboard#index", as: :dashboard
  get "calendar", to: "calendar#index", as: :calendar
  get "calendar/:date", to: "calendar#day", as: :calendar_day, constraints: { date: /\d{4}-\d{2}-\d{2}/ }
  resources :external_calendar_events, only: :show
  get "requests", to: "requests#index", as: :requests
  get "more", to: "more#show", as: :more
  get "today", to: "today#show", as: :today

  # /health is the deep end-to-end check (database, cache, jobs) for the Better
  # Stack uptime monitor. Don't point deploy or proxy checks at it: a Redis or
  # Sidekiq outage would block deploys and pull healthy web servers out of rotation.
  get "health", to: "health#show"
end
