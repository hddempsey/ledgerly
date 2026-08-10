module PlaidSync
  # This orchestrator is the single sync entry point used after Link, by manual
  # refresh, on the recurring schedule, and from verified webhooks.
  class Item
    UnexpectedError = Class.new(StandardError)

    def initialize(item, client: PlaidClient.build)
      @item = item
      @client = client
    end

    def call
      sync_marker = Time.current
      @item.update!(status: :syncing, last_synced_at: sync_marker, last_error_code: nil, last_error_message: nil)
      sync_marker = @item.last_synced_at
      # Fetch all remote responses before taking SQLite's write lock. Applying
      # the prepared operations in one short transaction gives the owner an
      # all-or-nothing local snapshot without blocking the UI during Plaid I/O.
      prepared = { accounts: Accounts.new(@item, client: @client).prepare }
      prepared[:transactions] = Transactions.new(@item, client: @client).prepare if @item.products.include?("transactions")
      prepared[:investments] = Investments.new(@item, client: @client).prepare if @item.products.include?("investments")
      results = nil
      applied = ApplicationRecord.transaction(requires_new: true) do
        current_item = PlaidItem.lock.find(@item.id)
        next false unless owns_sync?(current_item, sync_marker)

        results = prepared.transform_values(&:call)
        current_item.update!(status: :connected, last_synced_at: Time.current, last_successful_sync_at: Time.current)
        true
      end
      return { status: :superseded, results: {} } unless applied

      @item.reload
      { status: :ok, results: }
    rescue PlaidError => error
      return { status: :superseded, results: {} } unless owns_sync?(@item.reload, sync_marker)

      status = %w[ITEM_LOGIN_REQUIRED PENDING_DISCONNECT].include?(error.code) ? :needs_attention : :error
      # Reloading clears any prepared association objects after a rolled-back
      # transaction, so persisting status cannot accidentally autosave them.
      @item.reload.update!(status:, last_synced_at: Time.current, last_error_code: error.code, last_error_message: error.message)
      { status:, error_code: error.code, message: error.message, retryable: error.retryable }
    rescue StandardError
      if owns_sync?(@item.reload, sync_marker)
        @item.update!(
          status: :error,
          last_synced_at: Time.current,
          last_error_code: "PLAID_SYNC_ERROR",
          last_error_message: "Plaid synchronization failed unexpectedly."
        )
      end
      raise UnexpectedError, "Plaid synchronization failed unexpectedly."
    end

    private

    def owns_sync?(item, sync_marker)
      item.syncing? && item.last_synced_at == sync_marker
    end
  end
end
