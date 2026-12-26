module TransactionsHelper
  def signed_currency(transaction)
    code = transaction.iso_currency_code.presence || transaction.unofficial_currency_code.presence || "USD"
    value = transaction.signed_amount
    formatted = code == "USD" ? number_to_currency(value.abs) : "#{number_with_precision(value.abs, precision: 2)} #{code}"
    value.negative? ? "−#{formatted}" : "+#{formatted}"
  end

  def transaction_query(overrides = {})
    params.permit(:view, :account_id, :group_id, :q, :sort, :page, account_ids: []).to_h.merge(overrides)
  end
end
