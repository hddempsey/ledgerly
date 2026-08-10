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

  test "insight previews and results are encrypted at rest" do
    user = create_owner
    run = user.insight_runs.create!(
      date_from: Date.current,
      date_to: Date.current,
      context_preview: "synthetic-financial-context-canary",
      result_markdown: "synthetic-model-result-canary"
    )

    raw = InsightRun.connection.select_one("SELECT context_preview, result_markdown FROM insight_runs WHERE id = #{run.id.to_i}")
    assert_not_includes raw.fetch("context_preview"), "synthetic-financial-context-canary"
    assert_not_includes raw.fetch("result_markdown"), "synthetic-model-result-canary"
    assert_equal "synthetic-financial-context-canary", run.reload.context_preview
    assert_equal "synthetic-model-result-canary", run.result_markdown
  end

  test "sensitive parameter names are filtered before logging" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    filtered = filter.filter(
      password: "password-canary",
      access_token: "token-canary",
      api_key: "key-canary",
      context_preview: "context-canary",
      transactions: "transaction-canary",
      metadata: { accounts: [ { mask: "financial-metadata-canary" } ] },
      item_id: "plaid-item-canary",
      account_ids: [ "account-canary" ],
      amount: "amount-canary",
      q: "search-canary"
    )

    assert filtered.values.all? { |value| value == "[FILTERED]" }
  end
end
