require "ipaddr"

class ModelSetting < ApplicationRecord
  PROVIDERS = %w[ollama openai_compatible].freeze
  HOSTNAME_PATTERN = /\A(?=.{1,253}\z)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)*[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\z/i

  belongs_to :user
  encrypts :api_key

  validates :provider_type, inclusion: { in: PROVIDERS }
  validates :base_url, :model_identifier, presence: true
  validates :timeout_seconds, numericality: { only_integer: true, in: 1..300 }
  validate :base_url_is_secure

  def adapter
    ModelProviders.for(self)
  end

  private

  def base_url_is_secure
    uri = URI.parse(base_url.to_s)
    unless uri.is_a?(URI::HTTP) && valid_host?(uri.hostname) && uri.port.between?(1, 65_535)
      errors.add(:base_url, "must use a valid http or https URL")
      return
    end

    if uri.userinfo.present? || uri.query.present? || uri.fragment.present? || !uri.path.in?([ "", "/" ])
      errors.add(:base_url, "must not contain credentials, a query, a fragment, or a path")
      return
    end

    errors.add(:base_url, "must use https unless it is a loopback server") if uri.scheme == "http" && !loopback_host?(uri.hostname)
  rescue URI::InvalidURIError
    errors.add(:base_url, "is invalid")
  end

  def loopback_host?(host)
    host == "localhost" || IPAddr.new(host).loopback?
  rescue IPAddr::InvalidAddressError
    false
  end

  def valid_host?(host)
    return false if host.blank?

    IPAddr.new(host)
    true
  rescue IPAddr::InvalidAddressError
    host.to_s.match?(HOSTNAME_PATTERN)
  end
end
