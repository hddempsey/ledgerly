class Holding < ApplicationRecord
  belongs_to :user
  belongs_to :account
  belongs_to :security
  validates :security_id, uniqueness: { scope: :account_id }
end
