require "test_helper"

class PlaidErrorTest < ActiveSupport::TestCase
  test "uses safe display messages and classifies retryable API failures" do
    display = Plaid::ApiError.new(response_body: ::JSON.generate(
      error_code: "INTERNAL_SERVER_FAILURE",
      error_message: "Internal detail",
      display_message: "Please try again safely.",
      error_type: "API_ERROR"
    ))

    error = PlaidError.from_api(display)

    assert_equal "INTERNAL_SERVER_FAILURE", error.code
    assert_equal "Please try again safely.", error.message
    assert error.retryable

    fallback = PlaidError.from_api(Plaid::ApiError.new(response_body: "{}"))
    assert_equal "PLAID_ERROR", fallback.code
    assert_equal "Plaid could not complete the request.", fallback.message
    assert_not fallback.retryable
  end

  test "raw Plaid diagnostics and malformed codes never become user-facing" do
    canary = "synthetic-sensitive-Plaid-response-detail"
    api_error = Plaid::ApiError.new(response_body: ::JSON.generate(
      error_code: "invalid code containing private detail",
      error_message: canary,
      error_type: "INVALID_REQUEST"
    ))

    error = PlaidError.from_api(api_error)

    assert_equal "PLAID_ERROR", error.code
    assert_equal "Plaid could not complete the request.", error.message
    assert_not_includes error.message, canary
  end

  test "every valid but malformed JSON shape falls back without raising" do
    [ "null", "[]", '"string"', '{"display_message":{"private":"detail"}}' ].each do |body|
      error = assert_nothing_raised do
        PlaidError.from_api(Plaid::ApiError.new(response_body: body))
      end

      assert_equal "PLAID_ERROR", error.code
      assert_equal "Plaid could not complete the request.", error.message
    end
  end
end
