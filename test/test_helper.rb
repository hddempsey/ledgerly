ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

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
  end
end
