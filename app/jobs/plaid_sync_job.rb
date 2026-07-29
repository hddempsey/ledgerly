class PlaidSyncJob < ApplicationJob
  queue_as :default
  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  def perform(plaid_item_id)
    item = PlaidItem.find(plaid_item_id)
    result = PlaidSync::Item.new(item).call
    raise "Retryable Plaid synchronization failure" if result[:retryable]
  end
end
