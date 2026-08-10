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

  test "restarts from the original cursor after a pagination mutation" do
    user = create_owner
    account = create_plaid_account(user:)
    item = account.plaid_item
    item.update!(transactions_cursor: "original")
    mutation = plaid_api_error(code: "TRANSACTIONS_SYNC_MUTATION_DURING_PAGINATION", message: "Restart")
    response = OpenStruct.new(
      added: [], modified: [], removed: [], next_cursor: "finished", has_more: false
    )
    client = FakeClient.new([ mutation, response ])
    client.define_singleton_method(:transactions_sync) do |request|
      @cursors << request.cursor
      next_value = @responses.shift
      raise next_value if next_value.is_a?(Exception)
      next_value
    end

    assert_equal({ added: 0, modified: 0, removed: 0 }, PlaidSync::Transactions.new(item, client:).call)
    assert_equal [ "original", "original" ], client.cursors
    assert_equal "finished", item.reload.transactions_cursor
  end

  test "marks replaced pending rows and ignores transactions for unknown accounts" do
    user = create_owner
    account = create_plaid_account(user:)
    item = account.plaid_item
    pending = user.transactions.create!(
      account:, plaid_transaction_id: "pending", transaction_date: Date.current,
      name: "Pending", amount: 1, pending: true
    )
    replacement = plaid_transaction("posted", account.plaid_account_id, "Posted")
    replacement.pending_transaction_id = pending.plaid_transaction_id
    unknown = plaid_transaction("unknown", "missing-account", "Unknown")
    response = OpenStruct.new(
      added: [ replacement, unknown ], modified: [], removed: [],
      next_cursor: "done", has_more: false
    )

    PlaidSync::Transactions.new(item, client: FakeClient.new([ response ])).call

    assert pending.reload.removed?
    assert user.transactions.exists?(plaid_transaction_id: "posted")
    assert_not user.transactions.exists?(plaid_transaction_id: "unknown")
  end

  test "raises after exhausting mutation restarts" do
    user = create_owner
    item = create_plaid_account(user:).plaid_item
    errors = Array.new(3) { plaid_api_error(code: "TRANSACTIONS_SYNC_MUTATION_DURING_PAGINATION", message: "Restart") }
    client = FakeClient.new(errors)
    client.define_singleton_method(:transactions_sync) do |request|
      @cursors << request.cursor
      raise @responses.shift
    end

    assert_raises(PlaidError) { PlaidSync::Transactions.new(item, client:).call }
    assert_equal 3, client.cursors.length
  end

  test "uses Plaid personal finance categories when present" do
    user = create_owner
    account = create_plaid_account(user:)
    item = account.plaid_item
    transaction = plaid_transaction("categorized", account.plaid_account_id, "Categorized")
    transaction.personal_finance_category = OpenStruct.new(primary: "FOOD", detailed: "GROCERIES")
    response = OpenStruct.new(added: [ transaction ], modified: [], removed: [], next_cursor: "done", has_more: false)

    PlaidSync::Transactions.new(item, client: FakeClient.new([ response ])).call

    assert_equal "FOOD · GROCERIES", user.transactions.find_by!(plaid_transaction_id: "categorized").category
  end

  test "rolls back transaction changes when the cursor cannot be saved" do
    user = create_owner
    account = create_plaid_account(user:)
    item = account.plaid_item
    response = OpenStruct.new(
      added: [ plaid_transaction("atomic-row", account.plaid_account_id, "Must roll back") ],
      modified: [], removed: [], next_cursor: "unsaved-cursor", has_more: false
    )
    original_update = item.method(:update!)
    item.define_singleton_method(:update!) do |attributes|
      raise ActiveRecord::RecordInvalid, self if attributes.key?(:transactions_cursor)

      original_update.call(attributes)
    end

    assert_raises(ActiveRecord::RecordInvalid) do
      PlaidSync::Transactions.new(item, client: FakeClient.new([ response ])).call
    end
    assert_not user.transactions.exists?(plaid_transaction_id: "atomic-row")
    assert_nil item.reload.transactions_cursor
  end

  test "rejects an oversized staged snapshot before exhausting worker memory" do
    item = create_plaid_account(user: create_owner).plaid_item
    response = OpenStruct.new(
      added: [ Object.new, Object.new ], modified: [], removed: [],
      next_cursor: "too-large", has_more: false
    )

    error = stub_const(PlaidSync::Transactions, :MAX_STAGED_RECORDS, 1) do
      assert_raises(PlaidError) do
        PlaidSync::Transactions.new(item, client: FakeClient.new([ response ])).prepare
      end
    end

    assert_equal "PLAID_SYNC_TOO_LARGE", error.code
    assert_equal "Plaid synchronization snapshot is too large.", error.message
    assert_not error.retryable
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
