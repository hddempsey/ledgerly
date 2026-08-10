class InsightAnalysisJob < ApplicationJob
  RECOVERY_DELAY = 6.minutes

  queue_as :default

  def perform(insight_run_id)
    run = InsightRun.find(insight_run_id)
    claimed = run.with_lock do
      next false unless run.queued?

      run.update!(status: :running)
      true
    end
    return unless claimed

    # The provider timeout is capped at five minutes. A durable follow-up marks
    # delivery as unknown if the worker is killed after claiming the run; it
    # never resends financial data automatically.
    recovery = InsightRecoveryJob.set(wait: RECOVERY_DELAY).perform_later(run.id)
    raise ModelProviders::Error, "Could not queue safe analysis recovery." unless recovery

    messages = InsightContextBuilder.messages_for_preview(run.context_preview)
    result = run.user.model_setting&.adapter&.chat(messages:)
    raise ModelProviders::Error, "Configure a model provider in Settings first." if result.blank?

    run.update!(status: :completed, result_markdown: result, completed_at: Time.current)
  rescue ModelProviders::Error => error
    fail_run(run, error.message)
  rescue StandardError => error
    # Unexpected exceptions can include library details or request fragments.
    # Store a fixed message so financial context and credentials cannot escape.
    fail_run(run, "Analysis could not be completed.")
  end

  private

  def fail_run(run, message)
    run&.update!(status: :failed, error_message: message.to_s.first(500), completed_at: Time.current)
  end
end
