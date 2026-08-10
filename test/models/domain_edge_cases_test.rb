require "test_helper"

class DomainEdgeCasesTest < ActiveSupport::TestCase
  setup do
    @user = create_owner
    @account = create_plaid_account(user: @user)
  end

  test "account display currency labels and freshness use safe fallbacks" do
    @account.update!(official_name: "Official Checking", iso_currency_code: nil, unofficial_currency_code: "POINTS")
    assert_equal "Official Checking", @account.display_name
    assert_equal "POINTS", @account.currency
    assert_equal "Account 7", @account.anonymized_label(7)
    assert_not @account.stale?

    @account.update!(official_name: nil, unofficial_currency_code: nil, last_synced_at: 25.hours.ago)
    assert_equal @account.name, @account.display_name
    assert_equal "USD", @account.currency
    assert_equal "Account #{@account.id}", @account.anonymized_label
    assert @account.stale?
  end

  test "institution homepage validation accepts blank and HTTP but rejects unsafe values" do
    institution = @user.institutions.new(plaid_institution_id: "institution-1", name: "Bank")
    assert institution.valid?

    institution.homepage_url = "https://bank.example"
    assert institution.valid?

    institution.homepage_url = "ftp://bank.example"
    assert_not institution.valid?

    institution.homepage_url = "https://[invalid"
    assert_not institution.valid?
    assert_includes institution.errors[:homepage_url], "is invalid"
  end

  test "model URL validation handles malformed and non-IP hosts safely" do
    setting = @user.build_model_setting(base_url: "http://not-an-ip.example")
    assert_not setting.valid?

    setting.base_url = "http://[invalid"
    assert_not setting.valid?
    assert_includes setting.errors[:base_url], "is invalid"
  end

  test "Plaid products normalize duplicates and tolerate corrupt local JSON" do
    item = @account.plaid_item
    item.products = [ :transactions, "transactions", :investments ]
    assert_equal [ "transactions", "investments" ], item.products

    item.products_json = "not-json"
    assert_empty item.products
  end

  test "sessions cover absolute idle active and activity-touch boundaries" do
    active = @user.sessions.create!(last_seen_at: 10.minutes.ago, expires_at: 1.day.from_now)
    idle = @user.sessions.create!(last_seen_at: 13.hours.ago, expires_at: 1.day.from_now)
    absolute = @user.sessions.create!(last_seen_at: Time.current, expires_at: 1.minute.ago)

    assert_not active.expired?
    assert idle.expired?
    assert absolute.expired?
    assert_equal [ active.id ], @user.sessions.active.pluck(:id)

    old_activity = active.last_seen_at
    active.touch_activity!
    assert_operator active.reload.last_seen_at, :>, old_activity
    recent_activity = active.last_seen_at
    active.touch_activity!
    assert_equal recent_activity, active.reload.last_seen_at
  end

  test "transactions validate exactly one source and use display fallbacks" do
    invalid = @user.transactions.new(account: @account, transaction_date: Date.current, name: "Invalid", amount: 1)
    assert_not invalid.valid?

    invalid.plaid_transaction_id = "banking"
    invalid.investment_transaction_id = "investment"
    assert_not invalid.valid?

    investment = @user.transactions.new(
      account: @account,
      investment_transaction_id: "investment-only",
      transaction_date: Date.current,
      name: "Investment",
      amount: 1
    )
    assert investment.valid?
    assert_equal @user.transactions.order(transaction_date: :desc, id: :desc).to_sql, @user.transactions.sorted("recent").to_sql
    assert_equal @user.transactions.to_sql, @user.transactions.search(" ").to_sql

    investment.name = nil
    investment.merchant_name = "Merchant fallback"
    assert_equal "Merchant fallback", investment.display_name
    investment.merchant_name = nil
    investment.original_description = "Original fallback"
    assert_equal "Original fallback", investment.display_name
  end

  test "expired lockouts reset and clearing an already-clear login is harmless" do
    @user.update!(failed_login_attempts: 4, locked_until: 1.minute.ago)
    @user.record_failed_login!
    assert_equal 1, @user.reload.failed_login_attempts
    assert_nil @user.locked_until

    @user.clear_login_failures!
    assert_no_changes -> { @user.reload.updated_at } do
      @user.clear_login_failures!
    end
  end

  test "growth projection warns for negative stale balances and clamps horizons" do
    @account.update!(current_balance: -100, last_synced_at: 2.days.ago)
    @account.create_growth_assumption!(user: @user, annual_return_percent: 0, monthly_contribution: 0)

    result = GrowthProjection.new(accounts: [ @account ], horizon_years: 0).call
    assert_equal 13, result.projected.length
    assert result.warnings.any? { |warning| warning.include?("negative") }
    assert result.warnings.any? { |warning| warning.include?("stale") }

    long_result = GrowthProjection.new(accounts: [ @account ], horizon_years: 99).call
    assert_equal 241, long_result.projected.length
  end

  test "insight date ranges and selected-account ownership are validated" do
    run = @user.insight_runs.new(
      account_ids: [ @account.id, -1 ],
      date_from: Date.current,
      date_to: 1.day.ago.to_date,
      context_preview: "{}"
    )
    assert_not run.valid?
    assert_equal [ @account.id ], run.selected_accounts.pluck(:id)
  end
end
