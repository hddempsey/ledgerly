class AccountsController < ApplicationController
  def index
    @accounts = current_user.accounts.includes(:institution, :plaid_item).ordered
    @items = current_user.plaid_items.includes(:institution).order(:created_at)
  end

  def refresh
    current_user.plaid_items.find_each { |item| PlaidSyncJob.perform_later(item.id) }
    redirect_to accounts_path, notice: "Refresh queued. This page will show new data when synchronization completes."
  end
end
