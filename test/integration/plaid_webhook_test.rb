require "test_helper"

class PlaidWebhookTest < ActionDispatch::IntegrationTest
  test "rejects unsigned webhook requests without authentication or CSRF" do
    post plaid_webhook_path, params: { item_id: "item-1" }, as: :json

    assert_response :unauthorized
    assert_enqueued_jobs 0
  end

  test "a verified webhook requests retry when its sync job cannot be queued" do
    item = create_plaid_account(user: create_owner).plaid_item
    verifier = Object.new
    verifier.define_singleton_method(:valid?) { true }
    body = JSON.generate(item_id: item.plaid_item_id)

    with_singleton_method(PlaidWebhookVerifier, :new, ->(*_args) { verifier }) do
      with_singleton_method(PlaidSyncJob, :perform_later, ->(_id) { false }) do
        post plaid_webhook_path,
          params: body,
          headers: { "CONTENT_TYPE" => "application/json", "Plaid-Verification" => "synthetic-signature" }
      end
    end

    assert_response :service_unavailable
  end
end
