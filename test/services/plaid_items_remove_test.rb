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
end
