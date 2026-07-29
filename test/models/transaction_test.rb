require "test_helper"

class TransactionTest < ActiveSupport::TestCase
  setup do
    @user = create_owner
    @account = create_plaid_account(user: @user)
  end

  test "search covers full name, merchant, and original description" do
    create_transaction(id: "one", name: "Coffee subscription", merchant: "Roaster")
    create_transaction(id: "two", name: "Card purchase", original: "Neighborhood Market")

    assert_equal [ "one" ], @user.transactions.search("coffee").pluck(:plaid_transaction_id)
    assert_equal [ "one" ], @user.transactions.search("roaster").pluck(:plaid_transaction_id)
    assert_equal [ "two" ], @user.transactions.search("market").pluck(:plaid_transaction_id)
  end

  test "signed amount reverses Plaid's debit-positive convention" do
    outgoing = create_transaction(id: "out", amount: 42)
    incoming = create_transaction(id: "in", amount: -100)

    assert_equal(-42, outgoing.signed_amount)
    assert_equal 100, incoming.signed_amount
  end

  test "sorts use deterministic tie breakers" do
    older = create_transaction(id: "older", name: "Same", date: Date.new(2026, 1, 1), amount: 10)
    newer = create_transaction(id: "newer", name: "Same", date: Date.new(2026, 1, 2), amount: 10)

    assert_equal [ newer.id, older.id ], @user.transactions.sorted("name").pluck(:id)
    assert_equal [ newer.id, older.id ], @user.transactions.sorted("amount").pluck(:id)
  end

  private

  def create_transaction(id:, name: "Purchase", merchant: nil, original: nil, amount: 10, date: Date.current)
    @user.transactions.create!(
      account: @account,
      plaid_transaction_id: id,
      transaction_date: date,
      name:,
      merchant_name: merchant,
      original_description: original,
      amount:
    )
  end
end
