require "test_helper"

class WorkflowEdgeCasesTest < ActionDispatch::IntegrationTest
  class ConnectionAdapter
    def initialize(result)
      @result = result
    end

    def test_connection
      @result
    end
  end

  setup do
    @user = create_owner
    @account = create_plaid_account(user: @user)
    post session_path, params: { email: @user.email, password: "correct horse battery" }
  end

  test "manual account refresh queues every owned Plaid item" do
    create_plaid_account(user: @user)

    assert_enqueued_jobs @user.plaid_items.count, only: PlaidSyncJob do
      post refresh_accounts_path
    end
    assert_redirected_to accounts_path
  end

  test "invalid growth assumptions preserve a safe redirect and show an error" do
    patch growth_path, params: {
      account_ids: [ @account.id ],
      horizon: 5,
      assumptions: { @account.id.to_s => { annual_return_percent: 101, monthly_contribution: 0 } }
    }

    assert_redirected_to growth_path(account_ids: [ @account.id.to_s ], horizon: "5")
    follow_redirect!
    assert_select ".alert", text: /less than or equal to 100/
  end

  test "insight preview creation rejects missing accounts and invalid date ranges" do
    post insight_runs_path, params: {
      insight_run: { account_ids: [], date_from: Date.current, date_to: Date.current }
    }
    assert_response :unprocessable_entity
    assert_select ".alert.error", text: /Select at least one account/

    post insight_runs_path, params: {
      insight_run: { account_ids: [ @account.id ], date_from: Date.current, date_to: 1.day.ago.to_date }
    }
    assert_response :unprocessable_entity
    assert_select ".alert.error", text: /must be on or after/
  end

  test "insight send is explicit one-time and deletion remains owner scoped" do
    transaction = @user.transactions.create!(
      account: @account,
      plaid_transaction_id: "insight-flow",
      transaction_date: Date.current,
      name: "Approved",
      amount: 5
    )
    post insight_runs_path, params: {
      insight_run: { account_ids: [ @account.id ], date_from: transaction.transaction_date, date_to: transaction.transaction_date }
    }
    run = @user.insight_runs.last
    assert_redirected_to insight_run_path(run)
    assert run.draft?

    assert_enqueued_with(job: InsightAnalysisJob, args: [ run.id ]) do
      post send_to_model_insight_run_path(run)
    end
    assert run.reload.queued?

    assert_no_enqueued_jobs do
      post send_to_model_insight_run_path(run)
    end
    assert_redirected_to insight_run_path(run)

    delete insight_run_path(run)
    assert_redirected_to insight_runs_path
    assert_not InsightRun.exists?(run.id)
  end

  test "insight approval fails safely when the background job cannot be queued" do
    run = @user.insight_runs.create!(
      date_from: Date.current,
      date_to: Date.current,
      context_preview: "{}",
      status: :draft
    )

    with_singleton_method(InsightAnalysisJob, :perform_later, ->(_id) { false }) do
      post send_to_model_insight_run_path(run)
    end

    assert_redirected_to insight_run_path(run)
    assert run.reload.failed?
    assert_equal "The approved analysis could not be queued.", run.error_message
  end

  test "model settings render validation and connection outcomes safely" do
    patch model_setting_path, params: {
      model_setting: { provider_type: "ollama", base_url: "http://remote.example", model_identifier: "model", timeout_seconds: 5 }
    }
    assert_response :unprocessable_entity
    assert_select ".alert.error", text: /must use https/

    setting = @user.create_model_setting!
    success = ConnectionAdapter.new(ok: true, message: "Connected safely.")
    with_singleton_method(ModelProviders, :for, ->(_record) { success }) do
      post test_connection_model_setting_path, params: {
        model_setting: { provider_type: setting.provider_type, base_url: setting.base_url, model_identifier: setting.model_identifier, timeout_seconds: setting.timeout_seconds }
      }
    end
    assert_redirected_to model_setting_path
    follow_redirect!
    assert_select ".alert", text: /Connected safely/

    failure = ConnectionAdapter.new(ok: false, message: "Connection failed safely.")
    with_singleton_method(ModelProviders, :for, ->(_record) { failure }) do
      post test_connection_model_setting_path, params: {
        model_setting: { provider_type: setting.provider_type, base_url: setting.base_url, model_identifier: setting.model_identifier, timeout_seconds: setting.timeout_seconds }
      }
    end
    follow_redirect!
    assert_select ".alert", text: /Connection failed safely/
  end

  test "connection testing handles saved values and invalid unsaved values" do
    setting = @user.create_model_setting!
    adapter = ConnectionAdapter.new(ok: true, message: "Saved values connected.")
    with_singleton_method(ModelProviders, :for, ->(_record) { adapter }) do
      post test_connection_model_setting_path
    end
    follow_redirect!
    assert_select ".alert", text: /Saved values connected/

    post test_connection_model_setting_path, params: {
      model_setting: { provider_type: setting.provider_type, base_url: "http://remote.example", model_identifier: setting.model_identifier, timeout_seconds: 5 }
    }
    follow_redirect!
    assert_select ".alert", text: /must use https/
  end

  test "transaction pagination clamps requests beyond the final page" do
    get transactions_path, params: { page: 999 }

    assert_response :success
    assert_select ".pagination", text: /Page 1 of 1/
  end
end
