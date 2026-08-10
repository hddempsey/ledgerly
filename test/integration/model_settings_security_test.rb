require "test_helper"

class ModelSettingsSecurityTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_owner
    @setting = @user.create_model_setting!(api_key: "synthetic-model-key-canary")
    post session_path, params: { email: @user.email, password: "correct horse battery" }
  end

  test "never renders the decrypted API key" do
    get model_setting_path

    assert_response :success
    assert_not_includes response.body, "synthetic-model-key-canary"
    assert_select "input[name='model_setting[api_key]'][value]", count: 0
  end

  test "blank API key preserves the stored key" do
    patch model_setting_path, params: { model_setting: setting_params(api_key: "") }

    assert_redirected_to model_setting_path
    assert_equal "synthetic-model-key-canary", @setting.reload.api_key
  end

  test "a nonblank API key replaces the stored key" do
    patch model_setting_path, params: { model_setting: setting_params(api_key: "replacement-key") }

    assert_equal "replacement-key", @setting.reload.api_key
  end

  test "the explicit remove control clears the stored key" do
    patch model_setting_path, params: {
      model_setting: setting_params(api_key: "", remove_api_key: "1")
    }

    assert_nil @setting.reload.api_key
  end

  private

  def setting_params(api_key:, remove_api_key: "0")
    {
      provider_type: @setting.provider_type,
      base_url: @setting.base_url,
      model_identifier: @setting.model_identifier,
      timeout_seconds: @setting.timeout_seconds,
      api_key:,
      remove_api_key:
    }
  end
end
