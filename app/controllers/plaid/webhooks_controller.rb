module Plaid
  class WebhooksController < ApplicationController
    skip_before_action :verify_authenticity_token, :require_authentication, :refresh_session_activity

    def create
      raw_body = request.raw_post
      signature = request.headers["Plaid-Verification"]
      return head :unauthorized if signature.blank?
      return head :unauthorized unless PlaidWebhookVerifier.new(raw_body, signature).valid?

      payload = JSON.parse(raw_body)
      item = PlaidItem.find_by(plaid_item_id: payload["item_id"])
      return head :service_unavailable if item && !PlaidSyncJob.perform_later(item.id)

      head :accepted
    rescue JSON::ParserError
      head :bad_request
    end
  end
end
