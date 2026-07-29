class PlaidItem < ApplicationRecord
  belongs_to :user
  belongs_to :institution, optional: true
  has_many :accounts, dependent: :destroy

  encrypts :access_token
  enum :status, { connected: "connected", needs_attention: "needs_attention", syncing: "syncing", error: "error" }, validate: true

  validates :plaid_item_id, :access_token, presence: true
  validates :plaid_item_id, uniqueness: { scope: :user_id }

  def products
    JSON.parse(products_json)
  rescue JSON::ParserError
    []
  end

  def products=(value)
    self.products_json = Array(value).map(&:to_s).uniq.to_json
  end
end
