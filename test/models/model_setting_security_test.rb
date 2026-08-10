require "test_helper"

class ModelSettingSecurityTest < ActiveSupport::TestCase
  test "allows HTTP only for loopback model servers" do
    user = create_owner

    [
      "http://localhost:11434",
      "http://127.0.0.1:11434",
      "http://[::1]:11434",
      "https://models.example.com"
    ].each do |url|
      assert model_setting(user:, url:).valid?, url
    end

    [
      "http://models.example.com",
      "ftp://models.example.com",
      "https://user:password@models.example.com",
      "https://models.example.com?token=value",
      "https://models.example.com#fragment",
      "https://models.example.com/unexpected/base/path",
      "https://bad_host.example",
      "https://models.example.com:99999",
      "https://"
    ].each do |url|
      setting = model_setting(user:, url:)
      assert_not setting.valid?, url
      assert setting.errors[:base_url].present?, url
    end
  end

  private

  def model_setting(user:, url:)
    ModelSetting.new(
      user:,
      provider_type: "openai_compatible",
      base_url: url,
      model_identifier: "local-model",
      timeout_seconds: 5
    )
  end
end
