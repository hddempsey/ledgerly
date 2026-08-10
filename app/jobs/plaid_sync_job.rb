class PlaidSyncJob < ApplicationJob
  queue_as :default
  # Duplicate Plaid webhooks are expected. Solid Queue serializes all syncs for
  # one Item so an older response can never overwrite a newer cursor or balance.
  limits_concurrency key: ->(plaid_item_id) { plaid_item_id }, duration: 30.minutes
  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  def perform(plaid_item_id)
    item = PlaidItem.find(plaid_item_id)
    result = PlaidSync::Item.new(item).call
    raise "Retryable Plaid synchronization failure" if result[:retryable]
  end
end
