# Turns Plaid's JSON API errors into a safe, user-facing shape. The raw response
# is deliberately never logged because it may contain financial details.
class PlaidError < StandardError
  attr_reader :code, :retryable

  def initialize(code:, message:, retryable: false)
    @code = code
    @retryable = retryable
    super(message)
  end

  def self.from_api(error)
    body = JSON.parse(error.response_body.to_s)
    new(
      code: body["error_code"].presence || "PLAID_ERROR",
      message: body["display_message"].presence || body["error_message"].presence || "Plaid could not complete the request.",
      retryable: body["error_type"] == "API_ERROR" || body["error_code"].to_s.start_with?("INTERNAL_SERVER")
    )
  rescue JSON::ParserError
    new(code: "PLAID_ERROR", message: "Plaid could not complete the request.")
  end
end
