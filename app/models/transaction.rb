class Transaction < ApplicationRecord
  belongs_to :user
  belongs_to :account

  validates :transaction_date, :name, :amount, presence: true
  validate :one_source_identifier

  # Scopes are chainable query fragments. They do not load rows until the
  # controller actually iterates over the result.
  scope :visible, -> { where(removed: false) }
  scope :search, lambda { |query|
    next all if query.blank?

    escaped = sanitize_sql_like(query.strip.downcase)
    where("lower(name) LIKE :q OR lower(merchant_name) LIKE :q OR lower(original_description) LIKE :q", q: "%#{escaped}%")
  }

  def self.sorted(sort)
    # A deterministic secondary order prevents rows from jumping between pages
    # when two transactions share the same date/name/amount.
    case sort
    when "name"
      order(Arel.sql("lower(name) ASC"), transaction_date: :desc, id: :desc)
    when "amount"
      order(Arel.sql("ABS(amount) DESC"), transaction_date: :desc, id: :desc)
    else
      order(transaction_date: :desc, id: :desc)
    end
  end

  def signed_amount
    # Plaid reports money leaving an account as positive. The dashboard flips
    # that convention so spending is negative and deposits are positive.
    -amount
  end

  def merchant_key
    (merchant_name.presence || name).strip.downcase
  end

  def series_key
    [ account_id, amount.negative?, merchant_key ].join(":")
  end

  def display_name
    name.presence || merchant_name.presence || original_description
  end

  private

  def one_source_identifier
    return if plaid_transaction_id.present? ^ investment_transaction_id.present?

    errors.add(:base, "must have exactly one Plaid source identifier")
  end
end
