require "test_helper"

class TransactionsRequestTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_owner
    @account = create_plaid_account(user: @user)
    @user.transactions.create!(
      account: @account,
      plaid_transaction_id: "one",
      transaction_date: Date.current,
      name: "Searchable Grocer",
      amount: 20
    )
    post session_path, params: { email: @user.email, password: "correct horse battery" }
  end

  test "stable filter parameters render within the Turbo frame" do
    get transactions_path, params: { view: "account", account_id: @account.id, q: "grocer", sort: "amount", page: 1 }

    assert_response :success
    assert_select "turbo-frame#transactions"
    assert_select "strong", "Searchable Grocer"
    assert_select "input[name=q][value=grocer]"
    assert_select "option[selected][value=amount]"
  end
end
