class InsightRunsController < ApplicationController
  before_action :set_insight_run, only: %i[show destroy send_to_model]

  def index
    @insight_runs = current_user.insight_runs.order(created_at: :desc)
  end

  def new
    @accounts = current_user.accounts.ordered
    @insight_run = current_user.insight_runs.new(
      date_from: 30.days.ago.to_date,
      date_to: Date.current,
      account_ids: []
    )
  end

  def create
    @accounts = current_user.accounts.ordered
    @insight_run = current_user.insight_runs.new(insight_run_params)
    context = InsightContextBuilder.new(
      user: current_user,
      account_ids: @insight_run.account_ids,
      date_from: @insight_run.date_from,
      date_to: @insight_run.date_to
    ).call
    @insight_run.context_preview = context.preview
    @insight_run.transaction_count = context.count
    if @insight_run.save
      redirect_to @insight_run
    else
      render :new, status: :unprocessable_entity
    end
  rescue ArgumentError, InsightContextBuilder::TooManyTransactions => error
    @insight_run ||= current_user.insight_runs.new(insight_run_params)
    @insight_run.errors.add(:base, error.message)
    render :new, status: :unprocessable_entity
  end

  def show
  end

  def send_to_model
    queued = @insight_run.with_lock do
      next false unless @insight_run.draft?

      @insight_run.update!(status: :queued, sent_at: Time.current)
      true
    end
    if queued
      if InsightAnalysisJob.perform_later(@insight_run.id)
        redirect_to @insight_run, notice: "Approved context queued for analysis."
      else
        @insight_run.update!(
          status: :failed,
          error_message: "The approved analysis could not be queued.",
          completed_at: Time.current
        )
        redirect_to @insight_run, alert: "The approved analysis could not be queued."
      end
    else
      redirect_to @insight_run, alert: "This analysis has already been sent."
    end
  end

  def destroy
    @insight_run.destroy!
    redirect_to insight_runs_path, notice: "Local analysis deleted.", status: :see_other
  end

  private

  def set_insight_run
    @insight_run = current_user.insight_runs.find(params[:id])
  end

  def insight_run_params
    permitted = params.require(:insight_run).permit(:date_from, :date_to, account_ids: [])
    permitted[:account_ids] = Array(permitted[:account_ids]).reject(&:blank?).map(&:to_i)
    permitted
  end
end
