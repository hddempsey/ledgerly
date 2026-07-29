class PlaidPeriodicSyncJob < ApplicationJob
  queue_as :default

  # Fan out so one institution's failure does not stop other connections.
  def perform
    PlaidItem.find_each { |item| PlaidSyncJob.perform_later(item.id) }
  end
end
