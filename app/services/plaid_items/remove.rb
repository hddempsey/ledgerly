module PlaidItems
  # Revokes Plaid's access before deleting the encrypted token and cached local
  # records. If Plaid rejects the request, local data remains so the owner can
  # retry instead of losing the only access token capable of disconnecting it.
  class Remove
    Result = Data.define(:institution_name, :account_count)

    def initialize(item, client: PlaidClient.build)
      @item = item
      @client = client
    end

    def call
      institution = @item.institution
      result = Result.new(
        institution_name: institution&.name || "Institution",
        account_count: @item.accounts.count
      )

      @client.item_remove(Plaid::ItemRemoveRequest.new(access_token: @item.access_token))
      PlaidItem.transaction do
        @item.destroy!
        if institution && !institution.plaid_items.exists? && !institution.accounts.exists?
          institution.destroy!
        end
      end
      result
    rescue Plaid::ApiError => error
      raise PlaidError.from_api(error)
    end
  end
end
