class TransactionsController < ApplicationController
  PER_PAGE = 50

  def index
    @accounts = current_user.accounts.ordered
    @view = params[:view].presence_in(%w[all account]) || "all"
    @sort = params[:sort].presence_in(%w[recent name amount]) || "recent"
    @account = current_user.accounts.find_by(id: params[:account_id]) if @view == "account"

    # Starting from current_user is the ownership boundary. Even a guessed
    # account ID can never expand this query to another user's records.
    scope = current_user.transactions.visible.includes(account: :institution)
    scope = scope.where(account: @account) if @account
    scope = scope.search(params[:q]).sorted(@sort)

    @page = [ params[:page].to_i, 1 ].max
    @total_count = scope.count
    @total_pages = [ (@total_count.to_f / PER_PAGE).ceil, 1 ].max
    @page = @total_pages if @page > @total_pages
    @transactions = scope.offset((@page - 1) * PER_PAGE).limit(PER_PAGE)
  end
end
