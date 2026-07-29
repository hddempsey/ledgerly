require "test_helper"
require "ostruct"

class PlaidSyncTransactionsTest < ActiveSupport::TestCase
  class FakeClient
    attr_reader :cursors

    def initialize(responses)
      @responses = responses
      @cursors = []
    end

    def transactions_sync(request)
      @cursors << request.cursor
      @responses.shift
    end
  end

  test "paginates and idempotently reconciles added modified and removed rows" do
    user = create_owner
    account = create_plaid_account(user:)
    item = account.plaid_item
    removed = user.transactions.create!(
      account:, plaid_transaction_id: "removed", transaction_date: Date.current,
      name: "Old transaction", amount: 1
    )
    first = OpenStruct.new(
      added: [ plaid_transaction("added", account.plaid_account_id, "First page") ],
      modified: [],
      removed: [],
      next_cursor: "page-2",
      has_more: true
    )
    second = OpenStruct.new(
      added: [],
      modified: [ plaid_transaction("modified", account.plaid_account_id, "Changed") ],
      removed: [ OpenStruct.new(transaction_id: removed.plaid_transaction_id) ],
      next_cursor: "finished",
      has_more: false
    )
    client = FakeClient.new([ first, second ])

    result = PlaidSync::Transactions.new(item, client:).call

    assert_equal [ nil, "page-2" ], client.cursors
    assert_equal({ added: 1, modified: 1, removed: 1 }, result)
    assert user.transactions.find_by!(plaid_transaction_id: "added")
    assert user.transactions.find_by!(plaid_transaction_id: "modified")
    assert removed.reload.removed?
    assert_equal "finished", item.reload.transactions_cursor
  end

  private

  def plaid_transaction(id, account_id, name)
    OpenStruct.new(
      transaction_id: id,
      account_id:,
      pending_transaction_id: nil,
      date: Date.current,
      authorized_date: nil,
      name:,
      merchant_name: nil,
      original_description: nil,
      amount: 9.5,
      iso_currency_code: "USD",
      unofficial_currency_code: nil,
      category: [ "Shops" ],
      personal_finance_category: nil,
      pending: false
    )
  end
end
