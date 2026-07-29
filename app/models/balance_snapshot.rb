class BalanceSnapshot < ApplicationRecord
  belongs_to :user
  belongs_to :account
  validates :snapshot_date, :balance, presence: true
  validates :snapshot_date, uniqueness: { scope: :account_id }
end
