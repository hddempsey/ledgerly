class TransactionsController < ApplicationController
  PER_PAGE = 50

  def index
    @accounts = current_user.accounts.ordered
    @groups = current_user.account_groups.order(:name)
    @selected_ids = selected_ids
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

  def selected_ids
    ids = @accounts.map(&:id)
    case params[:view]
    when "all" then ids
    when "account" then ids & [ params[:account_id].to_i ]
    when "custom" then ids & Array(params.permit(account_ids: [])[:account_ids]).map(&:to_i)
    else
      @group = params[:group_id] ? @groups.find(params[:group_id]) : @groups.find(&:favorite?)
      @group ? ids & @group.member_ids : ids
    end
  end
end
