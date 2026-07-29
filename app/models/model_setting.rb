class ModelSetting < ApplicationRecord
  PROVIDERS = %w[ollama openai_compatible].freeze

  belongs_to :user
  encrypts :api_key

  validates :provider_type, inclusion: { in: PROVIDERS }
  validates :base_url, :model_identifier, presence: true
  validates :timeout_seconds, numericality: { only_integer: true, in: 1..300 }
  validate :base_url_is_http

  def adapter
    ModelProviders.for(self)
  end

  private

  def base_url_is_http
    uri = URI.parse(base_url.to_s)
    errors.add(:base_url, "must use http or https") unless uri.is_a?(URI::HTTP)
  rescue URI::InvalidURIError
    errors.add(:base_url, "is invalid")
  end
end
