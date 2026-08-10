module Plaid
  class ExchangesController < ApplicationController
    def create
      # Reject malformed local input before loading Plaid credentials or
      # constructing a client that could make an external request.
      public_token = params.require(:public_token)
      client = PlaidClient.build
      exchange = client.item_public_token_exchange(
        ::Plaid::ItemPublicTokenExchangeRequest.new(public_token:)
      )
      item = current_user.plaid_items.create!(
        institution: upsert_institution(client),
        plaid_item_id: exchange.item_id,
        access_token: exchange.access_token,
        products: [ requested_product ]
      )
      PlaidSyncJob.perform_later(item.id)
      render json: { redirect_url: accounts_path }, status: :created
    rescue ActionController::ParameterMissing
      render json: { error: "A Link public token is required." }, status: :unprocessable_entity
    rescue ::Plaid::ApiError => error
      safe_error = ::PlaidError.from_api(error)
      render json: { error: safe_error.message, code: safe_error.code }, status: :unprocessable_entity
    end

    private

    def requested_product
      params[:product] == "investments" ? "investments" : "transactions"
    end

    def upsert_institution(client)
      institution_id = params.dig(:metadata, :institution, :institution_id)
      return if institution_id.blank?

      response = client.institutions_get_by_id(
        ::Plaid::InstitutionsGetByIdRequest.new(
          institution_id:,
          country_codes: [ "US" ],
          options: ::Plaid::InstitutionsGetByIdRequestOptions.new(include_optional_metadata: true)
        )
      )
      data = response.institution
      current_user.institutions.find_or_initialize_by(plaid_institution_id: institution_id).tap do |institution|
        institution.update!(name: data.name, homepage_url: data.url, primary_color: data.primary_color)
      end
    rescue ::Plaid::ApiError
      # Optional metadata should never block a successful account connection.
      current_user.institutions.find_or_create_by!(plaid_institution_id: institution_id) do |institution|
        institution.name = params.dig(:metadata, :institution, :name).presence || "Connected institution"
      end
    end
  end
end
