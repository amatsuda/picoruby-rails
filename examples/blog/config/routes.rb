Rails.application.routes.draw do
  resources :posts, only: [:index, :create, :destroy]
  root "posts#index"
end
