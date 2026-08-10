require "test_helper"

class PlaidItemsRemoveTest < ActiveSupport::TestCase
  class FakeClient
    attr_reader :removed_token

    def item_remove(request)
      @removed_token = request.access_token
      Object.new
    end
  end

  test "revokes Plaid access before deleting all local Item data" do
    user = create_owner
    institution = user.institutions.create!(plaid_institution_id: "ins-paypal", name: "PayPal")
    item = user.plaid_items.create!(
      institution:,
      plaid_item_id: "item-paypal",
      access_token: "encrypted-access-token",
      products: [ "transactions" ]
    )
    account = user.accounts.create!(
      plaid_item: item,
      institution:,
      plaid_account_id: "paypal-account",
      name: "PayPal",
      account_type: "depository"
    )
    user.transactions.create!(
      account:,
      plaid_transaction_id: "paypal-transaction",
      transaction_date: Date.current,
      name: "Old PayPal transaction",
      amount: 1
    )
    client = FakeClient.new

    result = PlaidItems::Remove.new(item, client:).call

    assert_equal "encrypted-access-token", client.removed_token
    assert_equal "PayPal", result.institution_name
    assert_equal 1, result.account_count
    assert_not PlaidItem.exists?(item.id)
    assert_not Account.exists?(account.id)
    assert_not Transaction.exists?(plaid_transaction_id: "paypal-transaction")
    assert_not Institution.exists?(institution.id)
  end

  test "keeps local data when Plaid revocation fails" do
    user = create_owner
    account = create_plaid_account(user:)
    item = account.plaid_item
    client = Object.new
    client.define_singleton_method(:item_remove) { |_request| raise Plaid::ApiError.new(response_body: "not-json") }

    error = assert_raises(PlaidError) { PlaidItems::Remove.new(item, client:).call }

    assert_equal "Plaid could not complete the request.", error.message
    assert PlaidItem.exists?(item.id)
    assert Account.exists?(account.id)
  end

  test "handles items without institutions and preserves shared institutions" do
    user = create_owner
    first = create_plaid_account(user:)
    item_without_institution = first.plaid_item
    result = PlaidItems::Remove.new(item_without_institution, client: FakeClient.new).call
    assert_equal "Institution", result.institution_name

    institution = user.institutions.create!(plaid_institution_id: "shared", name: "Shared Bank")
    account_one = create_plaid_account(user:)
    account_two = create_plaid_account(user:)
    account_one.plaid_item.update!(institution:)
    account_one.update!(institution:)
    account_two.plaid_item.update!(institution:)
    account_two.update!(institution:)

    PlaidItems::Remove.new(account_one.plaid_item, client: FakeClient.new).call

    assert Institution.exists?(institution.id)
    assert PlaidItem.exists?(account_two.plaid_item.id)
  end
end
