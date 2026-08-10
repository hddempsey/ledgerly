module Plaid
  class ItemsController < ApplicationController
    def update_link_token
      item = current_user.plaid_items.find(params[:id])
      request = ::Plaid::LinkTokenCreateRequest.new(
        user: ::Plaid::LinkTokenCreateRequestUser.new(client_user_id: current_user.id.to_s),
        client_name: "Ledgerly Local",
        language: "en",
        country_codes: [ "US" ],
        access_token: item.access_token
      )
      render json: { link_token: PlaidClient.build.link_token_create(request).link_token }
    rescue ::Plaid::ApiError => error
      safe_error = ::PlaidError.from_api(error)
      render json: { error: safe_error.message, code: safe_error.code }, status: :unprocessable_entity
    end

    def complete_update
      item = current_user.plaid_items.find(params[:id])
      item.update!(status: :connected, last_error_code: nil, last_error_message: nil)
      PlaidSyncJob.perform_later(item.id)
      render json: { redirect_url: accounts_path }
    end

    def destroy
      item = current_user.plaid_items.find(params[:id])
      result = PlaidItems::Remove.new(item).call
      redirect_to accounts_path,
        notice: "#{result.institution_name} was disconnected and #{helpers.pluralize(result.account_count, "cached account")} was removed.",
        status: :see_other
    rescue ::PlaidError, KeyError => error
      redirect_to accounts_path, alert: "The connection could not be removed: #{error.message}", status: :see_other
    end
  end
end
