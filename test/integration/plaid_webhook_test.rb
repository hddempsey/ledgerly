require "test_helper"

class PlaidWebhookTest < ActionDispatch::IntegrationTest
  test "rejects unsigned webhook requests without authentication or CSRF" do
    post plaid_webhook_path, params: { item_id: "item-1" }, as: :json

    assert_response :unauthorized
    assert_enqueued_jobs 0
  end
end
