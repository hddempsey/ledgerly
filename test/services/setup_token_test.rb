require "test_helper"

class SetupTokenTest < ActiveSupport::TestCase
  test "validates file and environment tokens and fails closed for blanks" do
    token = SetupToken.generate!
    assert SetupToken.valid?(token)
    assert_not SetupToken.valid?(nil)

    original = ENV["FIRST_RUN_SETUP_TOKEN"]
    ENV["FIRST_RUN_SETUP_TOKEN"] = "environment-token"
    assert SetupToken.valid?("environment-token")
    assert_not SetupToken.valid?(token)
  ensure
    original.nil? ? ENV.delete("FIRST_RUN_SETUP_TOKEN") : ENV["FIRST_RUN_SETUP_TOKEN"] = original
    SetupToken.consume!
  end

  test "missing token files are invalid and consume is idempotent" do
    SetupToken.consume!
    assert_not SetupToken.valid?("anything")
    assert_nothing_raised { SetupToken.consume! }
  end
end
