class InsightAnalysisJob < ApplicationJob
  queue_as :default

  def perform(insight_run_id)
    run = InsightRun.find(insight_run_id)
    run.update!(status: :running)
    context = InsightContextBuilder.new(
      user: run.user,
      account_ids: run.account_ids,
      date_from: run.date_from,
      date_to: run.date_to
    ).call
    result = run.user.model_setting&.adapter&.chat(messages: context.messages)
    raise ModelProviders::Error, "Configure a model provider in Settings first." if result.blank?

    run.update!(status: :completed, result_markdown: result, completed_at: Time.current)
  rescue StandardError => error
    # Persist only the exception message; request bodies and model context never
    # enter application logs.
    run&.update!(status: :failed, error_message: error.message.to_s.first(500), completed_at: Time.current)
  end
end
