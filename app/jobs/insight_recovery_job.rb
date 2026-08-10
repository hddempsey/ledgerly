class InsightRecoveryJob < ApplicationJob
  queue_as :default

  def perform(insight_run_id)
    run = InsightRun.find_by(id: insight_run_id)
    return unless run

    run.with_lock do
      next unless run.running?

      run.update!(
        status: :failed,
        error_message: "Analysis delivery was interrupted; it was not sent again automatically.",
        completed_at: Time.current
      )
    end
  end
end
