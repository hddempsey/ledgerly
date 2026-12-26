# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :public_token, :access_token, :api_key,
  :context_preview, :result_markdown, :transactions, :metadata, :payload, :_key, :crypt,
  :salt, :certificate, :otp, :ssn, :cvv, :cvc, :item_id, :account_id,
  :account_ids, :spending_preferences, :transaction_id, :budget_ids, :category, :due, :group_name, :institution_id, :mask, :amount, :balance, :contribution,
  :annual_return, :date_from, :date_to, /\Aq\z/i
]
