class SpendingPreferencesController < ApplicationController
  def create
    current_user.with_lock do
      if params[:kind] == "membership"
        accounts = current_user.accounts
        ids = accounts.where(id: params.permit(budget_ids: [])[:budget_ids]).ids
        accounts.update_all(budgeted: false)
        accounts.where(id: ids).update_all(budgeted: true)
      else
        settings = current_user.spending_preferences.deep_dup
        apply(settings)
        current_user.update!(spending_preferences: settings)
      end
    end
    redirect_to transactions_path(view: "custom", account_ids: params.permit(account_ids: [])[:account_ids]), status: :see_other
  rescue ArgumentError
    render plain: "Check the category, amount and date.", status: :unprocessable_entity
  end

  private

  def apply(settings)
    kind = params[:kind]
    if kind == "limit"
      limits = settings["limits"] ||= {}
      label = category
      return limits.delete(label) if params[:amount].blank?

      limits[label] = amount
      return
    end

    raise ArgumentError unless kind.in?(%w[merchant transaction schedule])

    source = current_user.transactions.visible.find(params[:transaction_id])
    key = { "merchant" => source.merchant_key, "transaction" => source.id.to_s, "schedule" => source.series_key }.fetch(kind)
    rules = settings["#{kind}s"] ||= {}
    return rules.delete(key) if params[:reset] == "1"

    if kind == "schedule"
      rules[key] = if params[:dismissed] == "1"
        { "dismissed" => true }
      else
        { "amount" => amount, "due" => Date.iso8601(params[:due].to_s).iso8601 }
      end
    else
      rules[key] = { "source" => source.id, "category" => params[:excluded] == "1" ? nil : category }
    end
  end

  def amount
    value = params[:amount].to_s
    raise ArgumentError unless value.match?(/\A\d{1,10}(?:\.\d{1,2})?\z/)

    value
  end

  def category
    label = params[:category].to_s.strip
    raise ArgumentError unless label.length.in?(1..80)

    label
  end
end
