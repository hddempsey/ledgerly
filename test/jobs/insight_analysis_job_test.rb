require "test_helper"

class InsightAnalysisJobTest < ActiveJob::TestCase
  class RecordingAdapter
    attr_reader :messages, :calls

    def initialize(error: nil)
      @calls = 0
      @error = error
    end

    def chat(messages:)
      @calls += 1
      @messages = messages
      raise @error if @error

      "A safe result"
    end
  end

  test "sends the frozen preview instead of re-querying changed transactions" do
    user = create_owner
    account = create_plaid_account(user:)
    original = user.transactions.create!(
      account:,
      plaid_transaction_id: "approved-transaction",
      transaction_date: Date.current,
      name: "Approved purchase",
      amount: 12
    )
    context = InsightContextBuilder.new(
      user:,
      account_ids: [ account.id ],
      date_from: original.transaction_date,
      date_to: original.transaction_date
    ).call
    run = user.insight_runs.create!(
      account_ids: [ account.id ],
      date_from: original.transaction_date,
      date_to: original.transaction_date,
      context_preview: context.preview,
      transaction_count: context.count,
      status: :queued,
      sent_at: Time.current
    )
    user.create_model_setting!

    user.transactions.create!(
      account:,
      plaid_transaction_id: "unreviewed-transaction",
      transaction_date: Date.current,
      name: "Unreviewed purchase",
      amount: 99
    )
    adapter = RecordingAdapter.new

    original_provider_factory = ModelProviders.method(:for)
    ModelProviders.define_singleton_method(:for) { |_setting| adapter }
    InsightAnalysisJob.perform_now(run.id)

    financial_message = adapter.messages.find { |message| message[:role] == "user" }.fetch(:content)
    transmitted_json = financial_message.match(/<approved_transaction_context>\n(.*)\n<\/approved_transaction_context>/m).captures.sole
    assert_equal context.preview, transmitted_json
    assert_not_includes financial_message, "Unreviewed purchase"
    assert_equal "A safe result", run.reload.result_markdown
  ensure
    ModelProviders.define_singleton_method(:for, original_provider_factory) if original_provider_factory
  end

  test "a duplicate job cannot transmit an approved preview twice" do
    user = create_owner
    user.create_model_setting!
    run = user.insight_runs.create!(
      date_from: Date.current,
      date_to: Date.current,
      context_preview: "{}",
      status: :queued
    )
    adapter = RecordingAdapter.new

    with_singleton_method(ModelProviders, :for, ->(_setting) { adapter }) do
      2.times { InsightAnalysisJob.perform_now(run.id) }
    end

    assert_equal 1, adapter.calls
    assert run.reload.completed?
  end

  test "unexpected provider failures cannot persist financial context in an error" do
    user = create_owner
    user.create_model_setting!
    canary = "synthetic-private-financial-context"
    run = user.insight_runs.create!(
      date_from: Date.current,
      date_to: Date.current,
      context_preview: canary,
      status: :queued
    )
    adapter = RecordingAdapter.new(error: StandardError.new(canary))

    with_singleton_method(ModelProviders, :for, ->(_setting) { adapter }) do
      InsightAnalysisJob.perform_now(run.id)
    end

    assert_equal "Analysis could not be completed.", run.reload.error_message
    assert_not_includes run.error_message, canary
  end

  test "approved preview fields remain immutable after creation" do
    user = create_owner
    run = user.insight_runs.create!(
      account_ids: [ 1 ],
      date_from: Date.current,
      date_to: Date.current,
      context_preview: "approved",
      transaction_count: 1
    )

    assert_raises(ActiveRecord::ReadonlyAttributeError) do
      run.update!(context_preview: "changed", account_ids: [ 2 ], transaction_count: 2)
    end

    assert_equal "approved", run.reload.context_preview
    assert_equal [ 1 ], run.account_ids
    assert_equal 1, run.transaction_count
  end
end
