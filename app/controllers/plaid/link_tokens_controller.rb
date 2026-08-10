module Plaid
  class LinkTokensController < ApplicationController
    def create
      product = params[:product] == "investments" ? "investments" : "transactions"
      request = ::Plaid::LinkTokenCreateRequest.new(
        user: ::Plaid::LinkTokenCreateRequestUser.new(client_user_id: current_user.id.to_s),
        client_name: "Ledgerly Local",
        language: "en",
        country_codes: [ "US" ],
        products: [ product ],
        webhook: ENV["PLAID_WEBHOOK_URL"].presence
      )
      response = PlaidClient.build.link_token_create(request)
      render json: { link_token: response.link_token }
    rescue KeyError
      render json: { error: "Plaid credentials are not configured." }, status: :unprocessable_entity
    rescue ::Plaid::ApiError => error
      safe_error = ::PlaidError.from_api(error)
      render json: { error: safe_error.message, code: safe_error.code }, status: :unprocessable_entity
    end
  end
end
