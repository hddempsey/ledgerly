class InsightRun < ApplicationRecord
  belongs_to :user
  encrypts :context_preview
  encrypts :result_markdown
  attr_readonly :account_ids, :date_from, :date_to, :context_preview, :transaction_count

  enum :status, { draft: "draft", queued: "queued", running: "running", completed: "completed", failed: "failed" }, validate: true
  validates :date_from, :date_to, presence: true
  validate :valid_date_range
  after_update_commit :broadcast_status

  def selected_accounts
    user.accounts.where(id: account_ids)
  end

  private

  # Turbo Streams replaces the status/result card in an already-open browser
  # when the background job advances.
  def broadcast_status
    broadcast_replace_later_to(
      "insight_run_#{id}",
      target: ActionView::RecordIdentifier.dom_id(self),
      partial: "insight_runs/run",
      locals: { insight_run: self }
    )
  end

  def valid_date_range
    errors.add(:date_to, "must be on or after the start date") if date_from && date_to && date_to < date_from
  end
end
