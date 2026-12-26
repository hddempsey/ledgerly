class AccountGroupsController < ApplicationController
  def create
    groups = current_user.account_groups
    group = groups.find_or_initialize_by(name: params[:group_name].to_s.strip)
    ids = params.permit(account_ids: [])[:account_ids]
    group.member_ids = current_user.accounts.where(id: ids).ids
    AccountGroup.transaction do
      group.favorite = params[:favorite] == "1"
      if group.favorite?
        groups.where(favorite: true).where.not(id: group.id).update_all(favorite: false)
      end
      group.save!
    end
    redirect_to transactions_path(group_id: group.id), status: :see_other
  rescue ActiveRecord::RecordInvalid
    head :unprocessable_entity
  end
end
