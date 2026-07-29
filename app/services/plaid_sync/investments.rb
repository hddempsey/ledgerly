module PlaidSync
  # Normalizes holdings, securities, and investment activity into the same local
  # account/transaction views used for banking data.
  class Investments
    PAGE_SIZE = 100

    def initialize(item, client: PlaidClient.build)
      @item = item
      @client = client
    end

    def call
      holdings_count = sync_holdings
      transaction_count = sync_transactions
      { holdings: holdings_count, investment_transactions: transaction_count }
    rescue Plaid::ApiError => error
      raise PlaidError.from_api(error)
    end

    private

    def sync_holdings
      response = @client.investments_holdings_get(Plaid::InvestmentsHoldingsGetRequest.new(access_token: @item.access_token))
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

    def sync_transactions
      offset = 0
      rows = []
      accounts = @item.accounts.pluck(:plaid_account_id, :id).to_h
      loop do
        options = Plaid::InvestmentsTransactionsGetRequestOptions.new(count: PAGE_SIZE, offset:)
        request = Plaid::InvestmentsTransactionsGetRequest.new(
          access_token: @item.access_token,
          start_date: 2.years.ago.to_date,
          end_date: Date.current,
          options:
        )
        response = @client.investments_transactions_get(request)
        now = Time.current
        rows.concat(response.investment_transactions.filter_map do |transaction|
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
        end)
        offset += response.investment_transactions.length
        break if offset >= response.total_investment_transactions || response.investment_transactions.empty?
      end
      ActiveRecord::Base.logger.silence do
        Transaction.upsert_all(rows, unique_by: %i[user_id investment_transaction_id]) if rows.any?
      end
      rows.length
    end
  end
end
