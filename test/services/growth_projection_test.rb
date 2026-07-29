require "test_helper"

class GrowthProjectionTest < ActiveSupport::TestCase
  test "uses only real history and compounds monthly with contributions" do
    user = create_owner
    account = create_plaid_account(user:, type: "investment", subtype: "401k", balance: 1_200)
    account.balance_snapshots.create!(user:, snapshot_date: Date.new(2026, 1, 1), balance: 1_000)
    account.create_growth_assumption!(user:, annual_return_percent: 12, monthly_contribution: 100)

    result = GrowthProjection.new(accounts: [ account ], horizon_years: 1).call

    assert_equal({ Date.new(2026, 1, 1) => 1_000.to_d }, result.historical)
    assert_equal 13, result.projected.length
    assert_equal 1_312.to_d, result.projected.values.second
    assert result.warnings.any? { |warning| warning.include?("first real snapshot") }
  end

  test "omits accounts with missing balances" do
    user = create_owner
    account = create_plaid_account(user:, type: "investment", subtype: "ira", balance: nil)

    result = GrowthProjection.new(accounts: [ account ], horizon_years: 5).call

    assert_empty result.projected
    assert_includes result.warnings.first, "no current balance"
  end
end
