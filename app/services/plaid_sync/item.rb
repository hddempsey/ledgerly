module PlaidSync
  # This orchestrator is the single sync entry point used after Link, by manual
  # refresh, on the recurring schedule, and from verified webhooks.
  class Item
    def initialize(item, client: PlaidClient.build)
      @item = item
      @client = client
    end

    def call
      @item.update!(status: :syncing, last_synced_at: Time.current, last_error_code: nil, last_error_message: nil)
      results = { accounts: Accounts.new(@item, client: @client).call }
      results[:transactions] = Transactions.new(@item, client: @client).call if @item.products.include?("transactions")
      results[:investments] = Investments.new(@item, client: @client).call if @item.products.include?("investments")
      @item.update!(status: :connected, last_synced_at: Time.current, last_successful_sync_at: Time.current)
      { status: :ok, results: }
    rescue PlaidError => error
      status = %w[ITEM_LOGIN_REQUIRED PENDING_DISCONNECT].include?(error.code) ? :needs_attention : :error
      @item.update!(status:, last_synced_at: Time.current, last_error_code: error.code, last_error_message: error.message)
      { status:, error_code: error.code, message: error.message, retryable: error.retryable }
    end
  end
end
