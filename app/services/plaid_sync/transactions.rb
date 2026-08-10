module PlaidSync
  # `/transactions/sync` is cursor based. We collect every page before writing
  # anything so Plaid's "mutation during pagination" response can safely restart
  # from the original cursor without leaving a half-applied local state.
  class Transactions
    MAX_RESTARTS = 3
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
      original_cursor = @item.transactions_cursor
      attempts = 0

      begin
        added, modified, removed, next_cursor = fetch_all_pages(original_cursor)
      rescue PlaidError => error
        attempts += 1
        retry if error.code == "TRANSACTIONS_SYNC_MUTATION_DURING_PAGINATION" && attempts < MAX_RESTARTS
        raise
      end

      # Rails normally prints SQL values in development. Silence just this write
      # block so transaction descriptions never land in log/development.log.
      -> do
        ActiveRecord::Base.logger.silence do
          apply_changes(added:, modified:, removed:, next_cursor:)
        end
      end
    end

    private

    def fetch_all_pages(cursor)
      added = []
      modified = []
      removed = []

      loop do
        request = Plaid::TransactionsSyncRequest.new(access_token: @item.access_token, cursor:, count: 500)
        response = @client.transactions_sync(request)
        added.concat(response.added)
        modified.concat(response.modified)
        removed.concat(response.removed)
        ensure_staging_limit!(added.length + modified.length + removed.length)
        cursor = response.next_cursor
        break unless response.has_more
      end
      [ added, modified, removed, cursor ]
    rescue Plaid::ApiError => error
      raise PlaidError.from_api(error)
    end

    def ensure_staging_limit!(count)
      return if count <= MAX_STAGED_RECORDS

      raise PlaidError.new(
        code: "PLAID_SYNC_TOO_LARGE",
        message: "Plaid synchronization snapshot is too large.",
        retryable: false
      )
    end

    def apply_changes(added:, modified:, removed:, next_cursor:)
      account_ids = @item.accounts.pluck(:plaid_account_id, :id).to_h
      now = Time.current
      rows = (added + modified).filter_map do |transaction|
        account_id = account_ids[transaction.account_id]
        next unless account_id
        banking_attributes(transaction, account_id, now)
      end

      Transaction.transaction do
        Transaction.upsert_all(rows, unique_by: %i[user_id plaid_transaction_id]) if rows.any?
        removed_ids = removed.map(&:transaction_id)
        @item.user.transactions.where(plaid_transaction_id: removed_ids).update_all(removed: true, updated_at: now) if removed_ids.any?

        # When Plaid posts a formerly-pending charge it links the old ID. Hide
        # the old pending row while retaining it for local reconciliation.
        pending_ids = rows.filter_map { |row| row[:pending_transaction_id] }
        @item.user.transactions.where(plaid_transaction_id: pending_ids).update_all(removed: true, updated_at: now) if pending_ids.any?

        # Advance the cursor in the same transaction as the rows. If either write
        # fails, the next sync safely retries the same complete Plaid page set.
        @item.update!(transactions_cursor: next_cursor)
      end
      { added: added.length, modified: modified.length, removed: removed.length }
    end

    def banking_attributes(transaction, account_id, now)
      personal_category = transaction.personal_finance_category
      category = if personal_category
        [ personal_category.primary, personal_category.detailed ].compact.join(" · ")
      else
        Array(transaction.category).join(" · ").presence
      end

      {
        user_id: @item.user_id,
        account_id:,
        plaid_transaction_id: transaction.transaction_id,
        investment_transaction_id: nil,
        pending_transaction_id: transaction.pending_transaction_id,
        transaction_date: transaction.date,
        authorized_date: transaction.authorized_date,
        name: transaction.name,
        merchant_name: transaction.merchant_name,
        original_description: transaction.original_description,
        amount: transaction.amount,
        iso_currency_code: transaction.iso_currency_code,
        unofficial_currency_code: transaction.unofficial_currency_code,
        category:,
        pending: transaction.pending,
        removed: false,
        transaction_kind: "banking",
        metadata: {},
        created_at: now,
        updated_at: now
      }
    end
  end
end
