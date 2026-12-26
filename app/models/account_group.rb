class AccountGroup < ApplicationRecord
  belongs_to :user
  validates :name, presence: true, length: { maximum: 60 }
  validates :member_ids, presence: true
end
