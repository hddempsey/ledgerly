require "test_helper"

class BackgroundJobsTest < ActiveJob::TestCase
  test "periodic sync fans out one job per Plaid item" do
    user = create_owner
    2.times { create_plaid_account(user:) }

    assert_enqueued_jobs 2, only: PlaidSyncJob do
      PlaidPeriodicSyncJob.perform_now
    end
  end

  test "Plaid sync job raises only retryable service failures" do
    user = create_owner
    item = create_plaid_account(user:).plaid_item
    service = Object.new
    service.define_singleton_method(:call) { { status: :error, retryable: true } }

    with_singleton_method(PlaidSync::Item, :new, ->(*_args) { service }) do
      assert_raises(RuntimeError, "Retryable Plaid synchronization failure") do
        PlaidSyncJob.new.perform(item.id)
      end
    end

    service.define_singleton_method(:call) { { status: :error, retryable: false } }
    with_singleton_method(PlaidSync::Item, :new, ->(*_args) { service }) do
      assert_nothing_raised { PlaidSyncJob.new.perform(item.id) }
    end
  end

  test "Plaid sync jobs are serialized for each item" do
    item = create_plaid_account(user: create_owner).plaid_item
    job = PlaidSyncJob.new(item.id)

    assert job.concurrency_limited?
    assert_equal "PlaidSyncJob/#{item.id}", job.concurrency_key
    assert_equal 1, PlaidSyncJob.concurrency_limit
    assert_equal 30.minutes, PlaidSyncJob.concurrency_duration
  end

  test "insight failures store a bounded safe status without logging context" do
    user = create_owner
    run = user.insight_runs.create!(
      date_from: Date.current,
      date_to: Date.current,
      context_preview: "synthetic-context-canary",
      status: :queued
    )

    InsightAnalysisJob.perform_now(run.id)

    assert run.reload.failed?
    assert_equal "Configure a model provider in Settings first.", run.error_message
    assert_not_includes run.error_message, "synthetic-context-canary"
    assert run.completed_at.present?
  end

  test "insight failure also handles a configured setting with no adapter" do
    user = create_owner
    user.create_model_setting!
    run = user.insight_runs.create!(
      date_from: Date.current,
      date_to: Date.current,
      context_preview: "{}",
      status: :queued
    )

    with_singleton_method(ModelProviders, :for, ->(_setting) { nil }) do
      InsightAnalysisJob.perform_now(run.id)
    end

    assert run.reload.failed?
  end

  test "a deleted insight run is discarded without dereferencing nil" do
    assert_nothing_raised { InsightAnalysisJob.perform_now(-1) }
  end

  test "interrupted insight delivery becomes a safe terminal state without resending" do
    user = create_owner
    run = user.insight_runs.create!(
      date_from: Date.current,
      date_to: Date.current,
      context_preview: "synthetic-recovery-context",
      status: :running
    )

    InsightRecoveryJob.perform_now(run.id)

    assert run.reload.failed?
    assert_equal "Analysis delivery was interrupted; it was not sent again automatically.", run.error_message
    assert run.completed_at.present?

    run.update!(status: :completed)
    assert_no_changes -> { run.reload.status } do
      InsightRecoveryJob.perform_now(run.id)
    end
    assert_nothing_raised { InsightRecoveryJob.perform_now(-1) }
  end

  test "analysis stops safely when durable recovery cannot be queued" do
    user = create_owner
    user.create_model_setting!
    run = user.insight_runs.create!(
      date_from: Date.current,
      date_to: Date.current,
      context_preview: "{}",
      status: :queued
    )
    scheduler = Object.new
    scheduler.define_singleton_method(:perform_later) { |_id| false }

    with_singleton_method(InsightRecoveryJob, :set, ->(**_options) { scheduler }) do
      InsightAnalysisJob.perform_now(run.id)
    end

    assert run.reload.failed?
    assert_equal "Could not queue safe analysis recovery.", run.error_message
  end

  test "application base classes load under eager coverage" do
    assert ApplicationMailer < ActionMailer::Base
    assert ApplicationJob < ActiveJob::Base
    assert Security < ApplicationRecord
  end
end
