require "test_helper"

class EncryptionTest < ActiveSupport::TestCase
  test "Plaid access tokens and model keys are encrypted at rest" do
    user = create_owner
    item = user.plaid_items.create!(plaid_item_id: "item-1", access_token: "plain-plaid-secret", products: [])
    setting = user.create_model_setting!(api_key: "plain-model-secret")

    raw_token = PlaidItem.connection.select_value("SELECT access_token FROM plaid_items WHERE id = #{item.id.to_i}")
    raw_key = ModelSetting.connection.select_value("SELECT api_key FROM model_settings WHERE id = #{setting.id.to_i}")

    assert_not_includes raw_token, "plain-plaid-secret"
    assert_not_includes raw_key, "plain-model-secret"
    assert_equal "plain-plaid-secret", item.reload.access_token
    assert_equal "plain-model-secret", setting.reload.api_key
  end
end
