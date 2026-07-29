class Security < ApplicationRecord
  belongs_to :user
  has_many :holdings, dependent: :destroy
  validates :plaid_security_id, presence: true, uniqueness: { scope: :user_id }
end
