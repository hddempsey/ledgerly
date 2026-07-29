require "test_helper"

class PlaidClientTest < ActiveSupport::TestCase
  test "selects the Sandbox-specific secret" do
    with_environment(
      "PLAID_ENV" => "sandbox",
      "PLAID_SANDBOX_SECRET" => "sandbox-value",
      "PLAID_PRODUCTION_SECRET" => "production-value",
      "PLAID_SECRET" => nil
    ) do
      assert_equal "sandbox", PlaidClient.environment
      assert_equal "sandbox-value", PlaidClient.environment_secret
    end
  end

  test "selects the production-specific secret" do
    with_environment(
      "PLAID_ENV" => "production",
      "PLAID_SANDBOX_SECRET" => "sandbox-value",
      "PLAID_PRODUCTION_SECRET" => "production-value",
      "PLAID_SECRET" => nil
    ) do
      assert_equal "production", PlaidClient.environment
      assert_equal "production-value", PlaidClient.environment_secret
    end
  end

  test "rejects unknown Plaid environments" do
    with_environment("PLAID_ENV" => "development") do
      assert_raises(KeyError) { PlaidClient.environment }
    end
  end

  private

  def with_environment(values)
    original = values.to_h { |key, _value| [ key, ENV[key] ] }
    values.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
    yield
  ensure
    original.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
  end
end
