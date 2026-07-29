module PlaidSync
  # Refreshes account metadata/balances and records one real balance point per
  # account per day. `upsert_all` makes repeating the same sync harmless.
  class Accounts
    def initialize(item, client: PlaidClient.build)
      @item = item
      @client = client
    end

    def call
      response = @client.accounts_get(Plaid::AccountsGetRequest.new(access_token: @item.access_token))
      now = Time.current
      rows = response.accounts.map { |account| attributes_for(account, now) }
      Account.upsert_all(rows, unique_by: %i[user_id plaid_account_id])
      account_records = @item.accounts.reload.index_by(&:plaid_account_id)

      response.accounts.each do |account|
        record = account_records.fetch(account.account_id)
        next if account.balances.current.nil?

        BalanceSnapshot.upsert(
          {
            user_id: @item.user_id,
            account_id: record.id,
            snapshot_date: Date.current,
            balance: account.balances.current,
            iso_currency_code: account.balances.iso_currency_code,
            created_at: now,
            updated_at: now
          },
          unique_by: %i[account_id snapshot_date]
        )
      end
      { accounts: rows.length, snapshots: response.accounts.count { |account| account.balances.current.present? } }
    rescue Plaid::ApiError => error
      raise PlaidError.from_api(error)
    end

    private

    def attributes_for(account, now)
      {
        user_id: @item.user_id,
        plaid_item_id: @item.id,
        institution_id: @item.institution_id,
        plaid_account_id: account.account_id,
        name: account.name,
        official_name: account.official_name,
        account_type: account.type.to_s,
        subtype: account.subtype.to_s.presence,
        mask: account.mask,
        current_balance: account.balances.current,
        available_balance: account.balances.available,
        limit_balance: account.balances.limit,
        iso_currency_code: account.balances.iso_currency_code,
        unofficial_currency_code: account.balances.unofficial_currency_code,
        status: "connected",
        last_synced_at: now,
        created_at: now,
        updated_at: now
      }
    end
  end
end
