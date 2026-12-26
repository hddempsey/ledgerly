class TransactionsController < ApplicationController
  PER_PAGE = 50

  def index
    @accounts = current_user.accounts.ordered
    @groups = current_user.account_groups.order(:name)
    @selected_ids = selected_ids
    prepare_forecast
    @sort = params[:sort].presence_in(%w[recent name amount]) || "recent"
    scope = current_user.transactions.visible.where(account_id: @selected_ids).includes(account: :institution)
    scope = scope.search(params[:q]).sorted(@sort)

    @page = [ params[:page].to_i, 1 ].max
    @total_count = scope.count
    @total_pages = [ (@total_count.to_f / PER_PAGE).ceil, 1 ].max
    @page = @total_pages if @page > @total_pages
    @transactions = scope.offset((@page - 1) * PER_PAGE).limit(PER_PAGE)
  end

  private

  def prepare_forecast
    @settings = current_user.spending_preferences
    @limits = @settings.fetch("limits", {})
    selected = @accounts.select { |account| @selected_ids.include?(account.id) }
    budgeted = @accounts.select(&:in_budget?)
    @forecast = SpendingForecast.new(current_user, selected)
    @budget = selected == budgeted ? @forecast : SpendingForecast.new(current_user, budgeted)
    @categories = (@forecast.rows.keys | @budget.rows.keys | @limits.keys).sort_by do |label|
      excess = @budget.rows[label]&.total.to_d - @limits[label].to_d
      [ @limits.key?(label) && @budget.ready? ? -excess : Float::INFINITY, label ]
    end
    rules = %w[transaction merchant].flat_map do |kind|
      @settings.fetch("#{kind}s", {}).values.map { |rule| [ kind, rule ] }
    end
    sources = current_user.transactions.visible.where(account_id: @selected_ids, id: rules.map { |_, rule| rule["source"] }).index_by(&:id)
    @exceptions = rules.filter_map do |kind, rule|
      source = sources[rule["source"]]
      [ kind, rule, source ] if source
    end
  end

  def selected_ids
    ids = @accounts.map(&:id)
    case params[:view]
    when "all" then ids
    when "budget" then @accounts.select(&:in_budget?).map(&:id)
    when "account" then ids & [ params[:account_id].to_i ]
    when "custom" then ids & Array(params.permit(account_ids: [])[:account_ids]).map(&:to_i)
    else
      @group = params[:group_id] ? @groups.find(params[:group_id]) : @groups.find(&:favorite?)
      @group ? ids & @group.member_ids : ids
    end
  end
end
