require "test_helper"
require "digest"
require "ostruct"

class PlaidWebhookVerifierTest < ActiveSupport::TestCase
  KeyData = Data.define(:attributes) do
    def to_hash
      attributes
    end
  end

  class FakeClient
    def initialize(key_data)
      @key_data = key_data
    end

    def webhook_verification_key_get(_request)
      OpenStruct.new(key: KeyData.new(@key_data))
    end
  end

  setup do
    @body = JSON.generate(item_id: "item-1")
    @private_key = OpenSSL::PKey::EC.generate("prime256v1")
    @kid = "test-key"
  end

  test "accepts a fresh ES256 signature with a matching body hash" do
    assert verifier(iat: Time.current.to_i).valid?
  end

  test "rejects stale and implausibly future signatures" do
    assert_not verifier(iat: 6.minutes.ago.to_i).valid?
    assert_not verifier(iat: 2.minutes.from_now.to_i).valid?
  end

  test "rejects an expired verification key" do
    assert_not verifier(iat: Time.current.to_i, expired_at: 1.minute.ago.to_i).valid?
  end

  test "rejects a signature whose body hash does not match" do
    assert_not verifier(iat: Time.current.to_i, body_hash: "0" * 64).valid?
  end

  test "rejects malformed signatures without raising" do
    assert_not PlaidWebhookVerifier.new(@body, "not-a-jwt", client: FakeClient.new({})).valid?
  end

  test "rejects unsupported algorithms missing timestamps and mismatched keys" do
    hs_token = JWT.encode({ iat: Time.current.to_i, request_body_sha256: Digest::SHA256.hexdigest(@body) }, "secret", "HS256", kid: @kid)
    assert_not PlaidWebhookVerifier.new(@body, hs_token, client: FakeClient.new({})).valid?

    token_without_iat = JWT.encode({ request_body_sha256: Digest::SHA256.hexdigest(@body) }, @private_key, "ES256", kid: @kid)
    key_data = JWT::JWK.new(@private_key, kid: @kid).export
    assert_not PlaidWebhookVerifier.new(@body, token_without_iat, client: FakeClient.new(key_data)).valid?

    mismatched = key_data.merge(kid: "different-key")
    token = JWT.encode({ iat: Time.current.to_i, request_body_sha256: Digest::SHA256.hexdigest(@body) }, @private_key, "ES256", kid: @kid)
    assert_not PlaidWebhookVerifier.new(@body, token, client: FakeClient.new(mismatched)).valid?
  end

  private

  def verifier(iat:, body_hash: Digest::SHA256.hexdigest(@body), expired_at: nil)
    payload = { iat:, request_body_sha256: body_hash }
    token = JWT.encode(payload, @private_key, "ES256", kid: @kid)
    key_data = JWT::JWK.new(@private_key, kid: @kid).export
    key_data[:expired_at] = expired_at if expired_at
    PlaidWebhookVerifier.new(@body, token, client: FakeClient.new(key_data))
  end
end
