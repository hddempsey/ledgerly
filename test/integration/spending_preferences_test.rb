require "test_helper"

class SpendingPreferencesTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.zone.local(2026, 4, 30, 12)
    @user = create_owner
    @card = create_plaid_account(user: @user, type: "credit", name: "Card")
    @checking = create_plaid_account(user: @user)
    @a = purchase(@card, 180, "Cafe")
    @b = purchase(@checking, 370, "Hidden canary")
    post session_path, params: { email: @user.email, password: "correct horse battery" }
  end

  def purchase(account, amount, name)
    @user.transactions.create!(account:, transaction_date: Date.current, category: "Dining", amount:,
      name:, plaid_transaction_id: SecureRandom.hex)
  end

  def save(**params)
    post spending_preferences_path, params: { account_ids: [ @card.id ], **params }
  end

  test "filtered totals do not inflate overall headroom or disclose hidden receipts" do
    save(kind: "limit", category: "Dining", amount: "500")
    follow_redirect!
    assert_select ".forecast", text: /\$180.00/
    assert_select ".forecast", text: /\$550.00/
    assert_select ".forecast", text: /\$50.00 over/
    assert_not_includes response.body, "Hidden canary"
    save(kind: "membership", budget_ids: [ @checking.id ])
    follow_redirect!
    assert_select ".forecast", text: /\$370.00/
    assert_select ".forecast", text: /\$130.00 left/
    save(kind: "limit", category: "Dining", amount: "")
    assert_empty @user.reload.spending_preferences.fetch("limits")
  end

  test "transaction override wins over a merchant rule and can be disabled independently" do
    save(kind: "merchant", transaction_id: @a.id, category: "Private canary")
    future = purchase(@card, 25, "Cafe")
    save(kind: "transaction", transaction_id: @a.id, excluded: "1")
    @a.update!(category: "Imported")
    follow_redirect!
    assert_select ".forecast", text: /Private canary/
    assert_select ".forecast", text: /\$25.00/
    assert_not_includes @user.reload.spending_preferences_before_type_cast.to_s, "Private canary"
    save(kind: "transaction", transaction_id: @a.id, reset: "1")
    follow_redirect!
    assert_select ".forecast", text: /\$205.00/
    save(kind: "merchant", transaction_id: future.id, reset: "1")
    follow_redirect!
    assert_select ".forecast", text: /Imported/
  end

  test "invalid values and missing receipts are rejected and logged out writes cannot change preferences" do
    save(kind: "limit", amount: "-10", category: "Dining")
    assert_response :unprocessable_entity
    save(kind: "unknown")
    assert_response :unprocessable_entity
    save(kind: "transaction", transaction_id: -1)
    assert_response :not_found
    save(kind: "schedule", transaction_id: @a.id, amount: 1, due: "bad")
    assert_response :unprocessable_entity
    delete session_path
    save(kind: "membership")
    assert_redirected_to new_session_path
    assert_empty @user.reload.spending_preferences
  end

  test "scheduled item edits and dismissals are owner scoped" do
    save(kind: "schedule", transaction_id: @a.id, amount: "19", due: "2026-05-15")
    assert_equal "19", @user.reload.spending_preferences.dig("schedules", @a.series_key, "amount")
    save(kind: "schedule", transaction_id: @a.id, dismissed: "1")
    assert @user.reload.spending_preferences.dig("schedules", @a.series_key, "dismissed")
    save(kind: "schedule", transaction_id: @a.id, reset: "1")
    assert_empty @user.reload.spending_preferences["schedules"]
  end

  test "new limits and hidden rules never reveal a hidden merchant" do
    save(kind: "limit", category: " ", amount: "20")
    assert_response :unprocessable_entity
    save(kind: "limit", category: "Travel", amount: "20")
    save(kind: "transaction", transaction_id: @b.id, excluded: "1")
    follow_redirect!
    assert_select ".forecast", text: /Travel/
    assert_select ".forecast", text: /\$20.00 left/
    assert_not_includes response.body, "Hidden canary"
  end

  test "partial history and stale accounts are named without claiming a forecast" do
    @card.update!(last_synced_at: nil)
    get root_path
    assert_select ".coverage", text: /Partial history/
    assert_select ".coverage", text: /Stale/
    assert_select ".metrics", text: /Unavailable/
    assert_not_includes response.body, "access-secret"
  end

  test "a later merchant correction does not rewrite older receipts" do
    second = purchase(@card, 23, "Cafe")
    save(kind: "merchant", transaction_id: second.id, category: "Breakfast")
    follow_redirect!
    assert_select ".forecast", text: /\$180.00/
    assert_select ".forecast", text: /Breakfast/
    assert_select ".forecast", text: /\$23.00/
  end

  test "overall drilldown includes only budget accounts and shows selected bars even without limits" do
    save(kind: "membership", budget_ids: [ @card.id ])
    get transactions_path, params: { view: "budget" }
    assert_select ".transaction-table tbody tr", count: 1
    assert_select ".forecast meter[aria-label='Dining share of selected spending']"
    assert_not_includes response.body, "Hidden canary"
  end

  test "overages are ordered by largest projected dollar difference" do
    @b.update!(category: "Travel")
    save(kind: "limit", category: "Dining", amount: "120")
    save(kind: "limit", category: "Travel", amount: "250")
    follow_redirect!
    assert_equal %w[Travel Dining], css_select(".category-row > summary > span:first-child").map(&:text)
  end

  test "category and account preferences stay out of request logs" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    values = { "category" => "private-canary", "budget_ids" => [ 7711 ], "group_name" => "private-group", "amount" => "88.23" }
    assert_equal [ "[FILTERED]" ], filter.filter(values).values.uniq
  end
end
