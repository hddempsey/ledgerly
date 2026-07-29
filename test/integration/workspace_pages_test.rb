require "test_helper"

class WorkspacePagesTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_owner
    @account = create_plaid_account(user: @user, name: "Retirement", type: "investment", subtype: "401k")
    @account.balance_snapshots.create!(user: @user, snapshot_date: Date.current, balance: 1_000)
    @user.transactions.create!(
      account: @account,
      plaid_transaction_id: "workspace-transaction",
      transaction_date: Date.current,
      name: "Contribution",
      amount: -100
    )
    post session_path, params: { email: @user.email, password: "correct horse battery" }
  end

  test "authenticated workspace pages render their main controls" do
    get accounts_path
    assert_response :success
    assert_select "h1", "Accounts"
    assert_select "button", text: "Connect investment account"

    get growth_path
    assert_response :success
    assert_select "h1", "Asset Growth"
    assert_select ".chart-wrap > div[id^=chart-]"

    get insight_runs_path
    assert_response :success
    assert_select "h1", "Insights"

    get new_insight_run_path
    assert_response :success
    assert_select "input[type=date]", count: 2

    get model_setting_path
    assert_response :success
    assert_select "h1", "Model provider"
  end

  test "growth assumptions update only through owned account keys" do
    patch growth_path, params: {
      account_ids: [ @account.id ],
      horizon: 10,
      assumptions: {
        @account.id.to_s => { annual_return_percent: 7.5, monthly_contribution: 250, ignored: "no" }
      }
    }

    assert_redirected_to growth_path(account_ids: [ @account.id.to_s ], horizon: "10")
    assumption = @account.reload.growth_assumption
    assert_equal 7.5.to_d, assumption.annual_return_percent
    assert_equal 250.to_d, assumption.monthly_contribution
  end
end
