require "test_helper"

class SpendingDashboardTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_owner
    @accounts = %w[Checking Savings Card].map do |name|
      account = create_plaid_account(user: @user, name:)
      @user.transactions.create!(account:, name: "Receipt #{name}", amount: 10, transaction_date: Date.current, plaid_transaction_id: name)
      account
    end
    @ids = @accounts.map(&:id)
    post session_path, params: { email: @user.email, password: "correct horse battery" }
  end

  test "overlapping groups, changing default and temporary selection stay independent" do
    post account_groups_path, params: { group_name: "Home", account_ids: @ids.first(2), favorite: "1" }
    assert_redirected_to transactions_path(group_id: @user.account_groups.sole.id)
    post account_groups_path, params: { group_name: "Travel", account_ids: @ids.last(2) }
    get root_path
    assert_select ".transaction-table tbody tr", count: 2
    assert_select ".transaction-table", text: /Receipt Checking/
    assert_select ".transaction-table", text: /Receipt Card/, count: 0
    get transactions_path, params: { view: "custom", account_ids: [ @ids.last ], q: "Receipt" }
    assert_select ".transaction-table tbody tr", count: 1
    assert_select "turbo-frame input[name='account_ids[]'][value='#{@ids.last}']"
    post account_groups_path, params: { group_name: "Travel", account_ids: @ids.last(1), favorite: "1" }
    post account_groups_path, params: { group_name: "Travel", account_ids: @ids.last(1), favorite: "1" }
    assert_equal 2, @user.account_groups.count
    assert_equal "Travel", @user.account_groups.where(favorite: true).sole.name
    get root_path
    assert_select ".transaction-table tbody tr", count: 1
    get transactions_path, params: { view: "all" }
    assert_select ".transaction-table tbody tr", count: 3
  end

  test "empty selection and unknown ids never expand the result" do
    [ { view: "custom" }, { view: "account", account_id: -1 }, { view: "custom", account_ids: [ -1 ] } ].each do |query|
      get transactions_path, params: query
      assert_select ".transaction-table tbody tr", count: 0
    end
    get transactions_path, params: { group_id: -1 }
    assert_response :not_found
    post account_groups_path, params: { group_name: "Bad", account_ids: [ -1 ] }
    assert_response :unprocessable_entity
    post account_groups_path, params: { group_name: " ", account_ids: @ids }
    assert_response :unprocessable_entity
    assert_empty @user.account_groups
  end

  test "group names are escaped and writes require login" do
    post account_groups_path, params: { group_name: "<script>canary</script>", account_ids: @ids }
    follow_redirect!
    assert_includes response.body, "&lt;script&gt;canary"
    assert_not_includes response.body, "<script>canary"
    delete session_path
    assert_no_difference "AccountGroup.count" do
      post account_groups_path, params: { group_name: "Private", account_ids: @ids }
      assert_redirected_to new_session_path
    end
  end
end
