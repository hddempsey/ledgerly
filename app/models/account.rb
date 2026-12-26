class Account < ApplicationRecord
  ELIGIBLE_GROWTH_TYPES = %w[investment depository].freeze
  ELIGIBLE_GROWTH_SUBTYPES = %w[401k 403B ira roth sep ira savings cash management].freeze

  belongs_to :user
  belongs_to :plaid_item
  belongs_to :institution, optional: true
  has_many :transactions, dependent: :destroy
  has_many :holdings, dependent: :destroy
  has_many :balance_snapshots, dependent: :destroy
  has_one :growth_assumption, dependent: :destroy

  validates :plaid_account_id, :name, :account_type, presence: true
  validates :plaid_account_id, uniqueness: { scope: :user_id }

  scope :ordered, -> { order(:name, :id) }
  scope :growth_eligible, lambda {
    where(account_type: ELIGIBLE_GROWTH_TYPES)
      .where("account_type = 'investment' OR lower(subtype) IN (?)", ELIGIBLE_GROWTH_SUBTYPES.map(&:downcase))
  }

  def in_budget?
    return budgeted unless budgeted.nil?

    account_type == "credit" || subtype.in?(%w[checking savings])
  end

  def display_name
    official_name.presence || name
  end

  def anonymized_label(position = nil)
    [ "Account", position || id ].join(" ")
  end

  def currency
    iso_currency_code.presence || unofficial_currency_code.presence || "USD"
  end

  def stale?
    last_synced_at.blank? || last_synced_at < 24.hours.ago
  end
end
