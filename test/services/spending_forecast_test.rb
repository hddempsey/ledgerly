require "test_helper"

class SpendingForecastTest < ActiveSupport::TestCase
  setup do
    travel_to Time.zone.local(2026, 4, 20, 12)
    @user = create_owner
    @account = create_plaid_account(user: @user)
    @today = Date.current
  end

  def receipt(amount, date, name: "Cafe", category: "Dining", **attributes)
    @user.transactions.create!(account: @account, plaid_transaction_id: SecureRandom.hex,
      transaction_date: date, name:, category:, amount:, **attributes)
  end

  def forecast
    SpendingForecast.new(@user, [ @account ])
  end

  test "monthly bills replace estimates on posting and never enter the flexible pace" do
    receipt(600, @today - 89)
    receipt(120, @today)
    [ 2, 1 ].each { |months| receipt(30, (@today << months) + 5, name: "Club") }
    receipt(30, @today, name: "Club", pending: true)
    receipt(800, @today, removed: true)
    result = forecast
    row = result.rows.fetch("Dining")
    assert_equal 120, row.posted
    assert_equal 30, row.pending
    assert_equal 30, row.bills
    assert_equal 8, row.daily
    assert_equal 230, row.total
    assert_equal 90, result.days.fetch(@account.id)
    receipt(30, @today, name: "Club")
    assert_equal 230, forecast.rows.fetch("Dining").total
  end

  test "short histories use observed calendar days and missing or stale inputs suppress estimates" do
    assert_not forecast.ready?
    receipt(100, @today - 9)
    assert_equal 10, forecast.rows.fetch("Dining").daily
    assert forecast.ready?
    @account.update!(last_synced_at: 25.hours.ago)
    assert_not forecast.ready?
    assert_not SpendingForecast.new(@user, []).ready?
  end

  test "card payments, transfers, income, foreign currency and investments stay out of spending" do
    receipt(100, @today, category: "FOOD_AND_DRINK · FOOD_AND_DRINK_RESTAURANT")
    receipt(-20, @today, category: "FOOD_AND_DRINK")
    receipt(50, @today, category: "LOAN_PAYMENTS · LOAN_PAYMENTS_CREDIT_CARD_PAYMENT")
    receipt(50, @today, category: "TRANSFER_OUT")
    receipt(-200, @today, category: "INCOME")
    receipt(65, @today, iso_currency_code: "CAD")
    receipt(70, @today, transaction_kind: "investment")
    receipt(5, @today, category: nil)
    assert_equal 80, forecast.rows.fetch("Food and drink").posted
    assert_equal 5, forecast.rows.fetch("Uncategorized").posted
    assert_equal 2, forecast.rows.size
  end

  test "recurring deposits are reported separately and irregular purchases stay flexible" do
    3.times { |n| receipt(-900, @today - 14 * n, name: "Payroll", category: "INCOME") }
    3.times { |n| receipt(10 + 40 * n, @today - 7 * n, name: "Shop") }
    assert_equal "Payroll", forecast.recurring.sole.source.name
    assert_equal @today + 14, forecast.recurring.sole.due
    assert_equal 0, forecast.rows.fetch("Dining").bills
  end

  test "weekly bills repeat only through month end, with correction and dismissal" do
    items = 3.times.map { |n| receipt(25, @today - 7 * n, name: "Classes") }
    assert_equal 25, forecast.rows.fetch("Dining").bills
    key = items.first.series_key
    @user.update!(spending_preferences: { "schedules" => { key => { "due" => "2026-04-22", "amount" => "24" } } })
    assert_equal 48, forecast.rows.fetch("Dining").bills
    @user.update!(spending_preferences: { "schedules" => { key => { "dismissed" => true } } })
    assert_equal 0, forecast.rows.fetch("Dining").bills
  end

  test "unrelated equal purchases, old pending entries and excluded bills do not inflate the projection" do
    receipt(10, @today - 30, pending: true)
    [ 0, 3, 9 ].each { |offset| receipt(15, @today - offset, name: "Lunch") }
    [ 24, 54 ].each { |offset| receipt(100, @today - offset, category: "TRANSFER_OUT", name: "Own transfer") }
    result = forecast
    assert_equal 0, result.rows.fetch("Dining").pending
    assert_equal 0, result.rows.fetch("Dining").bills
    assert_equal 45, result.rows.fetch("Dining").posted
    assert_equal [ "Dining" ], result.rows.keys
  end

  test "weekly series with missed dates counts only future occurrences" do
    [ 10, 17, 24 ].each { |offset| receipt(12, @today - offset) }
    assert_equal 12, forecast.rows.fetch("Dining").bills
  end

  test "an unclassified deposit cannot cancel grocery spending" do
    receipt(-1500, @today, category: nil, name: "Direct deposit")
    receipt(30, @today, category: nil)
    assert_equal 30, forecast.rows.fetch("Uncategorized").posted
  end

  test "a bill still due today is included until posted" do
    [ 1, 2 ].each { |n| receipt(40, @today << n) }
    assert_equal 40, forecast.rows.fetch("Dining").bills
  end
end
