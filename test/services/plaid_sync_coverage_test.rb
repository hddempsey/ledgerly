require "test_helper"
require "ostruct"
require "stringio"

class PlaidSyncCoverageTest < ActiveSupport::TestCase
  class AccountsClient
    def initialize(response: nil, error: nil)
      @response = response
      @error = error
    end

    def accounts_get(_request)
      raise @error if @error
      @response
    end
  end

  class InvestmentsClient
    def initialize(holdings_response:, transaction_responses:)
      @holdings_response = holdings_response
      @transaction_responses = transaction_responses
    end

    def investments_holdings_get(_request)
      raise @holdings_response if @holdings_response.is_a?(Exception)
      @holdings_response
    end

    def investments_transactions_get(_request)
      @transaction_responses.shift
    end
  end

  setup do
    @user = create_owner
    @account = create_plaid_account(user: @user)
    @item = @account.plaid_item
  end

  test "account sync upserts metadata and only real balance snapshots" do
    response = OpenStruct.new(accounts: [
      plaid_account("new-account", "Savings", 250),
      plaid_account("no-current-balance", "Credit", nil)
    ])

    result = PlaidSync::Accounts.new(@item, client: AccountsClient.new(response:)).call

    assert_equal({ accounts: 2, snapshots: 1 }, result)
    savings = @item.accounts.find_by!(plaid_account_id: "new-account")
    assert_equal 250.to_d, savings.current_balance
    assert_equal 250.to_d, savings.balance_snapshots.find_by!(snapshot_date: Date.current).balance
    assert_empty @item.accounts.find_by!(plaid_account_id: "no-current-balance").balance_snapshots
  end

  test "account sync converts raw Plaid errors" do
    client = AccountsClient.new(error: plaid_api_error(message: "Accounts unavailable"))

    error = assert_raises(PlaidError) { PlaidSync::Accounts.new(@item, client:).call }

    assert_equal "Accounts unavailable", error.message
  end

  test "investment sync paginates known holdings and transactions idempotently" do
    @item.update!(products: [ "investments" ])
    security = OpenStruct.new(
      security_id: "security-1", name: "Index Fund", ticker_symbol: "IDX",
      type: "etf", iso_currency_code: "USD", close_price: 10,
      close_price_as_of: Date.current
    )
    holding = OpenStruct.new(
      account_id: @account.plaid_account_id, security_id: security.security_id,
      quantity: 2, institution_price: 10, institution_value: 20,
      cost_basis: 15, iso_currency_code: "USD"
    )
    unknown_holding = holding.dup
    unknown_holding.account_id = "unknown"
    holdings_response = OpenStruct.new(securities: [ security ], holdings: [ holding, unknown_holding ])
    first_transaction = investment_transaction("investment-1", @account.plaid_account_id)
    unknown_transaction = investment_transaction("unknown", "unknown")
    responses = [
      OpenStruct.new(investment_transactions: [ first_transaction, unknown_transaction ], total_investment_transactions: 3),
      OpenStruct.new(investment_transactions: [ investment_transaction("investment-2", @account.plaid_account_id) ], total_investment_transactions: 3)
    ]
    client = InvestmentsClient.new(holdings_response:, transaction_responses: responses)

    result = PlaidSync::Investments.new(@item, client:).call

    assert_equal({ holdings: 1, investment_transactions: 2 }, result)
    assert_equal 1, @account.holdings.count
    assert_equal [ "investment-1", "investment-2" ], @account.transactions.where(transaction_kind: "investment").order(:investment_transaction_id).pluck(:investment_transaction_id)
  end

  test "investment sync stops on an empty page and converts Plaid errors" do
    empty = OpenStruct.new(securities: [], holdings: [])
    client = InvestmentsClient.new(
      holdings_response: empty,
      transaction_responses: [ OpenStruct.new(investment_transactions: [], total_investment_transactions: 5) ]
    )
    assert_equal({ holdings: 0, investment_transactions: 0 }, PlaidSync::Investments.new(@item, client:).call)

    failing = InvestmentsClient.new(holdings_response: plaid_api_error(message: "Investments unavailable"), transaction_responses: [])
    assert_equal "Investments unavailable", assert_raises(PlaidError) { PlaidSync::Investments.new(@item, client: failing).call }.message
  end

  test "investment staging rejects an oversized snapshot before transaction pagination" do
    securities = 2.times.map do |index|
      OpenStruct.new(security_id: "security-#{index}")
    end
    client = InvestmentsClient.new(
      holdings_response: OpenStruct.new(securities:, holdings: []),
      transaction_responses: []
    )

    error = stub_const(PlaidSync::Investments, :MAX_STAGED_RECORDS, 1) do
      assert_raises(PlaidError) { PlaidSync::Investments.new(@item, client:).prepare }
    end

    assert_equal "PLAID_SYNC_TOO_LARGE", error.code
    assert_not error.retryable
  end

  test "item orchestration records success attention and retryable errors" do
    success_service = Object.new
    success_service.define_singleton_method(:call) { { count: 1 } }
    replacement = ->(*_args, **_kwargs) { success_service }
    @item.update!(products: [ "transactions", "investments" ])

    success_service.define_singleton_method(:prepare) { -> { { count: 1 } } }
    with_singleton_method(PlaidSync::Accounts, :new, replacement) do
      with_singleton_method(PlaidSync::Transactions, :new, replacement) do
        with_singleton_method(PlaidSync::Investments, :new, replacement) do
          result = PlaidSync::Item.new(@item, client: Object.new).call
          assert_equal :ok, result[:status]
          assert @item.reload.connected?
          assert @item.last_successful_sync_at.present?
        end
      end
    end

    attention_service = Object.new
    attention_service.define_singleton_method(:prepare) { raise PlaidError.new(code: "ITEM_LOGIN_REQUIRED", message: "Reconnect", retryable: false) }
    with_singleton_method(PlaidSync::Accounts, :new, ->(*_args, **_kwargs) { attention_service }) do
      result = PlaidSync::Item.new(@item, client: Object.new).call
      assert_equal :needs_attention, result[:status]
      assert @item.reload.needs_attention?
    end

    retry_service = Object.new
    retry_service.define_singleton_method(:prepare) { raise PlaidError.new(code: "INTERNAL_SERVER_ERROR", message: "Retry", retryable: true) }
    with_singleton_method(PlaidSync::Accounts, :new, ->(*_args, **_kwargs) { retry_service }) do
      result = PlaidSync::Item.new(@item, client: Object.new).call
      assert_equal :error, result[:status]
      assert result[:retryable]
      assert @item.reload.error?
    end
  end

  test "item orchestration skips products that were not requested" do
    @item.update!(products: [])
    accounts_service = Object.new
    accounts_service.define_singleton_method(:prepare) { -> { { accounts: 0 } } }

    with_singleton_method(PlaidSync::Accounts, :new, ->(*_args, **_kwargs) { accounts_service }) do
      result = PlaidSync::Item.new(@item, client: Object.new).call
      assert_equal({ accounts: { accounts: 0 } }, result[:results])
    end
  end

  test "item orchestration rolls back earlier financial writes when a later service fails" do
    @item.update!(products: [ "transactions" ])
    item = @item
    user = @user
    writing_service = Object.new
    writing_service.define_singleton_method(:prepare) do
      lambda do
        item.accounts.create!(
          user:,
          plaid_account_id: "must-roll-back",
          name: "Must roll back",
          account_type: "depository"
        )
        { accounts: 1 }
      end
    end
    failing_service = Object.new
    failing_service.define_singleton_method(:prepare) do
      -> { raise PlaidError.new(code: "INTERNAL_SERVER_ERROR", message: "Later failure", retryable: true) }
    end

    with_singleton_method(PlaidSync::Accounts, :new, ->(*_args, **_kwargs) { writing_service }) do
      with_singleton_method(PlaidSync::Transactions, :new, ->(*_args, **_kwargs) { failing_service }) do
        result = PlaidSync::Item.new(@item, client: Object.new).call
        assert_equal :error, result[:status]
      end
    end

    persisted_count = Account.uncached do
      Account.where(plaid_account_id: "must-roll-back").count
    end
    assert_equal 0, persisted_count
  end

  test "an older prepared sync cannot overwrite a newer sync after a concurrency lease expires" do
    @item.update!(products: [])
    item = @item
    newer_marker = 1.minute.from_now
    staged_service = Object.new
    staged_service.define_singleton_method(:prepare) do
      item.update_columns(last_synced_at: newer_marker, status: "connected")
      lambda do
        item.accounts.create!(
          user: item.user,
          plaid_account_id: "stale-sync-row",
          name: "Stale row",
          account_type: "depository"
        )
      end
    end

    result = with_singleton_method(PlaidSync::Accounts, :new, ->(*_args, **_kwargs) { staged_service }) do
      PlaidSync::Item.new(@item, client: Object.new).call
    end

    assert_equal :superseded, result[:status]
    assert_not @item.accounts.exists?(plaid_account_id: "stale-sync-row")
    assert_in_delta newer_marker, @item.reload.last_synced_at, 0.001
    assert @item.connected?
  end

  test "unexpected local sync errors persist only a safe status and remain retryable" do
    canary = "synthetic-sensitive-local-sync-error"
    failing_service = Object.new
    failing_service.define_singleton_method(:prepare) { -> { raise StandardError, canary } }

    error = with_singleton_method(PlaidSync::Accounts, :new, ->(*_args, **_kwargs) { failing_service }) do
      assert_raises(PlaidSync::Item::UnexpectedError) do
        PlaidSync::Item.new(@item, client: Object.new).call
      end
    end

    assert_equal "Plaid synchronization failed unexpectedly.", error.message
    assert @item.reload.error?
    assert_equal "PLAID_SYNC_ERROR", @item.last_error_code
    assert_equal "Plaid synchronization failed unexpectedly.", @item.last_error_message
    assert_not_includes @item.last_error_message, canary
  end

  test "errors from superseded syncs cannot overwrite the newer sync status" do
    [
      PlaidError.new(code: "INTERNAL_SERVER_ERROR", message: "Old Plaid failure", retryable: true),
      StandardError.new("Old local failure")
    ].each do |stale_error|
      @item.update!(status: :connected, last_error_code: nil, last_error_message: nil)
      item = @item
      staged_service = Object.new
      staged_service.define_singleton_method(:prepare) do
        item.update_columns(last_synced_at: 1.minute.from_now, status: "connected")
        raise stale_error
      end

      with_singleton_method(PlaidSync::Accounts, :new, ->(*_args, **_kwargs) { staged_service }) do
        if stale_error.is_a?(PlaidError)
          assert_equal :superseded, PlaidSync::Item.new(@item, client: Object.new).call[:status]
        else
          assert_raises(PlaidSync::Item::UnexpectedError) do
            PlaidSync::Item.new(@item, client: Object.new).call
          end
        end
      end

      assert @item.reload.connected?
      assert_nil @item.last_error_code
      assert_nil @item.last_error_message
    end
  end

  test "account and investment synchronization never logs financial canaries" do
    account_canary = "synthetic-private-account-name"
    balance_canary = "987654.32"
    account_response = OpenStruct.new(accounts: [ plaid_account("log-account", account_canary, BigDecimal(balance_canary)) ])

    account_logs = capture_active_record_logs do
      PlaidSync::Accounts.new(@item, client: AccountsClient.new(response: account_response)).call
    end

    assert_not_includes account_logs, account_canary
    assert_not_includes account_logs, balance_canary

    security_canary = "synthetic-private-security-name"
    security = OpenStruct.new(
      security_id: "log-security", name: security_canary, ticker_symbol: "LOG",
      type: "etf", iso_currency_code: "USD", close_price: BigDecimal("876543.21"),
      close_price_as_of: Date.current
    )
    holding = OpenStruct.new(
      account_id: @account.plaid_account_id, security_id: security.security_id,
      quantity: 2, institution_price: 10, institution_value: BigDecimal("765432.10"),
      cost_basis: 15, iso_currency_code: "USD"
    )
    client = InvestmentsClient.new(
      holdings_response: OpenStruct.new(securities: [ security ], holdings: [ holding ]),
      transaction_responses: [ OpenStruct.new(investment_transactions: [], total_investment_transactions: 0) ]
    )

    investment_logs = capture_active_record_logs do
      PlaidSync::Investments.new(@item, client:).call
    end

    assert_not_includes investment_logs, security_canary
    assert_not_includes investment_logs, "765432.1"
  end

  private

  def capture_active_record_logs
    previous_logger = ActiveRecord::Base.logger
    output = StringIO.new
    ActiveRecord::Base.logger = ActiveSupport::Logger.new(output)
    yield
    output.string
  ensure
    ActiveRecord::Base.logger = previous_logger
  end

  def plaid_account(id, name, current)
    balances = OpenStruct.new(
      current:, available: current, limit: nil,
      iso_currency_code: "USD", unofficial_currency_code: nil
    )
    OpenStruct.new(
      account_id: id, name:, official_name: nil, type: :depository,
      subtype: :savings, mask: "0000", balances:
    )
  end

  def investment_transaction(id, account_id)
    OpenStruct.new(
      investment_transaction_id: id,
      account_id:,
      date: Date.current,
      name: "Investment activity",
      amount: 5,
      iso_currency_code: "USD",
      unofficial_currency_code: nil,
      type: "buy",
      subtype: "stock"
    )
  end
end
