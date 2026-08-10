require "digest"

class PlaidWebhookVerifier
  MAX_TOKEN_AGE = 5.minutes
  FUTURE_CLOCK_TOLERANCE = 30.seconds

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
    key_data = response.key.to_hash.stringify_keys
    expired_at = Integer(key_data.delete("expired_at"), exception: false)
    return false if key_data["kid"] != header["kid"] || (expired_at && expired_at <= Time.current.to_i)

    key = JWT::JWK.import(key_data).public_key
    payload, = JWT.decode(@signed_jwt, key, true, algorithm: "ES256")
    issued_at = Integer(payload["iat"], exception: false)
    return false unless issued_at&.between?(
      MAX_TOKEN_AGE.ago.to_i,
      FUTURE_CLOCK_TOLERANCE.from_now.to_i
    )

    expected = payload["request_body_sha256"].to_s
    actual = Digest::SHA256.hexdigest(@raw_body)
    expected.present? && ActiveSupport::SecurityUtils.secure_compare(expected, actual)
  rescue JWT::DecodeError, Plaid::ApiError, ArgumentError, NoMethodError
    false
  end
end
