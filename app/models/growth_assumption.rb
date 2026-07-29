class GrowthAssumption < ApplicationRecord
  belongs_to :user
  belongs_to :account
  validates :account_id, uniqueness: true
  validates :annual_return_percent, numericality: { greater_than_or_equal_to: -100, less_than_or_equal_to: 100 }
  validates :monthly_contribution, numericality: true
end
