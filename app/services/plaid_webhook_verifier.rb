require "digest"

class PlaidWebhookVerifier
  # Plaid signs a JWT and embeds a SHA-256 hash of the exact request body. Both
  # signature and body hash must match before a webhook may enqueue work.
  def initialize(raw_body, signed_jwt, client: PlaidClient.build)
    @raw_body = raw_body
    @signed_jwt = signed_jwt
    @client = client
  end

  def valid?
    header = JWT.decode(@signed_jwt, nil, false).last
    return false unless header["alg"] == "ES256" && header["kid"].present?

    response = @client.webhook_verification_key_get(
      Plaid::WebhookVerificationKeyGetRequest.new(key_id: header["kid"])
    )
    key = JWT::JWK.import(response.key.to_hash).public_key
    payload, = JWT.decode(@signed_jwt, key, true, algorithm: "ES256")
    expected = payload["request_body_sha256"].to_s
    actual = Digest::SHA256.hexdigest(@raw_body)
    expected.present? && ActiveSupport::SecurityUtils.secure_compare(expected, actual)
  rescue JWT::DecodeError, Plaid::ApiError, ArgumentError, NoMethodError
    false
  end
end
