ENV["RAILS_ENV"] ||= "test"

# Coverage must start before Rails loads application code or those boot-time
# lines and branches would be invisible to the report.
require "simplecov"
SimpleCov.start "rails"
require_relative "../config/environment"
require "rails/test_help"
require "webmock/minitest"

# Unit and integration tests must never contact real financial or model APIs.
# Loopback remains available for Capybara, Selenium, and intentionally local
# model-server tests.
WebMock.disable_net_connect!(allow_localhost: true)

module ActiveSupport
  class TestCase
    # A single process gives SimpleCov one deterministic result set. This suite
    # is deliberately small and prioritizes repeatability over parallel speed.
    parallelize(workers: 1)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    def create_owner(email: "owner@example.com")
      User.create!(email:, password: "correct horse battery", password_confirmation: "correct horse battery")
    end

    def create_plaid_account(user:, name: "Checking", type: "depository", subtype: "checking", balance: 1_000)
      item = user.plaid_items.create!(
        plaid_item_id: "item-#{SecureRandom.hex(4)}",
        access_token: "access-secret",
        products: [ "transactions" ]
      )
      user.accounts.create!(
        plaid_item: item,
        plaid_account_id: "account-#{SecureRandom.hex(4)}",
        name:,
        account_type: type,
        subtype:,
        current_balance: balance,
        iso_currency_code: "USD",
        last_synced_at: Time.current
      )
    end

    def with_singleton_method(object, name, replacement)
      original = object.method(name)
      object.define_singleton_method(name, replacement)
      yield
    ensure
      object.define_singleton_method(name, original) if original
    end

    def plaid_api_error(code: "INVALID_REQUEST", message: "Safe Plaid error", type: "INVALID_REQUEST")
      Plaid::ApiError.new(
        message: "synthetic SDK error",
        response_body: ::JSON.generate(error_code: code, error_message: message, display_message: message, error_type: type)
      )
    end
  end
end
