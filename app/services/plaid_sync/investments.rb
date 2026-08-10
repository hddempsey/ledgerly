module PlaidSync
  # Normalizes holdings, securities, and investment activity into the same local
  # account/transaction views used for banking data.
  class Investments
    PAGE_SIZE = 100
    MAX_STAGED_RECORDS = 100_000

    def initialize(item, client: PlaidClient.build)
      @item = item
      @client = client
    end

    def call
      operation = prepare
      ApplicationRecord.transaction(requires_new: true) { operation.call }
    end

    def prepare
      holdings_response = fetch_holdings
      staged_count = holdings_response.securities.length + holdings_response.holdings.length
      ensure_staging_limit!(staged_count)
      investment_transactions = fetch_transactions(staged_count:)
      lambda do
        ActiveRecord::Base.logger.silence do
          {
            holdings: apply_holdings(holdings_response),
            investment_transactions: apply_transactions(investment_transactions)
          }
        end
      end
    rescue Plaid::ApiError => error
      raise PlaidError.from_api(error)
    end

    private

    def fetch_holdings
      @client.investments_holdings_get(Plaid::InvestmentsHoldingsGetRequest.new(access_token: @item.access_token))
    end

    def apply_holdings(response)
      now = Time.current
      security_rows = response.securities.map do |security|
        {
          user_id: @item.user_id,
          plaid_security_id: security.security_id,
          name: security.name,
          ticker_symbol: security.ticker_symbol,
          security_type: security.type,
          iso_currency_code: security.iso_currency_code,
          close_price: security.close_price,
          close_price_as_of: security.close_price_as_of,
          created_at: now,
          updated_at: now
        }
      end
      Security.upsert_all(security_rows, unique_by: %i[user_id plaid_security_id]) if security_rows.any?
      securities = @item.user.securities.pluck(:plaid_security_id, :id).to_h
      accounts = @item.accounts.pluck(:plaid_account_id, :id).to_h

      holding_rows = response.holdings.filter_map do |holding|
        next unless accounts[holding.account_id] && securities[holding.security_id]
        {
          user_id: @item.user_id,
          account_id: accounts[holding.account_id],
          security_id: securities[holding.security_id],
          quantity: holding.quantity,
          institution_price: holding.institution_price,
          institution_value: holding.institution_value,
          cost_basis: holding.cost_basis,
          iso_currency_code: holding.iso_currency_code,
          created_at: now,
          updated_at: now
        }
      end
      Holding.upsert_all(holding_rows, unique_by: %i[account_id security_id]) if holding_rows.any?
      holding_rows.length
    end

    def fetch_transactions(staged_count:)
      offset = 0
      transactions = []
      loop do
        options = Plaid::InvestmentsTransactionsGetRequestOptions.new(count: PAGE_SIZE, offset:)
        request = Plaid::InvestmentsTransactionsGetRequest.new(
          access_token: @item.access_token,
          start_date: 2.years.ago.to_date,
          end_date: Date.current,
          options:
        )
        response = @client.investments_transactions_get(request)
        transactions.concat(response.investment_transactions)
        ensure_staging_limit!(staged_count + transactions.length)
        offset += response.investment_transactions.length
        break if offset >= response.total_investment_transactions || response.investment_transactions.empty?
      end
      transactions
    end

    def ensure_staging_limit!(count)
      return if count <= MAX_STAGED_RECORDS

      raise PlaidError.new(
        code: "PLAID_SYNC_TOO_LARGE",
        message: "Plaid synchronization snapshot is too large.",
        retryable: false
      )
    end

    def apply_transactions(transactions)
      now = Time.current
      accounts = @item.accounts.pluck(:plaid_account_id, :id).to_h
      rows = transactions.filter_map do |transaction|
        next unless accounts[transaction.account_id]
        {
          user_id: @item.user_id,
          account_id: accounts[transaction.account_id],
          plaid_transaction_id: nil,
          investment_transaction_id: transaction.investment_transaction_id,
          transaction_date: transaction.date,
          name: transaction.name,
          amount: transaction.amount,
          iso_currency_code: transaction.iso_currency_code,
          unofficial_currency_code: transaction.unofficial_currency_code,
          category: [ transaction.type, transaction.subtype ].compact.join(" · "),
          pending: false,
          removed: false,
          transaction_kind: "investment",
          metadata: {},
          created_at: now,
          updated_at: now
        }
      end
      Transaction.upsert_all(rows, unique_by: %i[user_id investment_transaction_id]) if rows.any?
      rows.length
    end
  end
end
