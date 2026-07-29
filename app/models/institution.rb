class Institution < ApplicationRecord
  belongs_to :user
  has_many :plaid_items, dependent: :nullify
  has_many :accounts, dependent: :nullify

  validates :plaid_institution_id, :name, presence: true
  validates :plaid_institution_id, uniqueness: { scope: :user_id }
  validate :homepage_must_be_http

  private

  def homepage_must_be_http
    return if homepage_url.blank?

    uri = URI.parse(homepage_url)
    errors.add(:homepage_url, "must use http or https") unless uri.is_a?(URI::HTTP)
  rescue URI::InvalidURIError
    errors.add(:homepage_url, "is invalid")
  end
end
