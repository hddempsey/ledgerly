class GrowthController < ApplicationController
  HORIZONS = [ 1, 5, 10, 20 ].freeze

  def show
    load_growth
  end

  def update
    # Dynamic account IDs are narrowed through the owner's association first;
    # each value hash then permits only the two editable numeric fields.
    requested_ids = params.fetch(:assumptions, {}).keys
    current_user.accounts.where(id: requested_ids).find_each do |account|
      values = params.require(:assumptions)
        .require(account.id.to_s)
        .permit(:annual_return_percent, :monthly_contribution)
      assumption = account.growth_assumption || account.build_growth_assumption(user: current_user)
      assumption.update!(values)
    end
    redirect_to growth_path(growth_query), notice: "Scenario assumptions saved."
  rescue ActiveRecord::RecordInvalid => error
    redirect_to growth_path(growth_query), alert: error.record.errors.full_messages.to_sentence
  end

  private

  def load_growth
    @accounts = current_user.accounts.growth_eligible.includes(:growth_assumption, :balance_snapshots).ordered
    @selected_ids = Array(params[:account_ids]).map(&:to_i) & @accounts.ids
    @selected_ids = @accounts.ids if params[:account_ids].nil?
    @selected_accounts = @accounts.select { |account| @selected_ids.include?(account.id) }
    @horizon = params[:horizon].to_i.presence_in(HORIZONS) || 5
    @projection = GrowthProjection.new(accounts: @selected_accounts, horizon_years: @horizon).call
  end

  def growth_query
    { account_ids: Array(params[:account_ids]), horizon: params[:horizon] }
  end
end
