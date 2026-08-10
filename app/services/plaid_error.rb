# Turns Plaid's JSON API errors into a safe, user-facing shape. The raw response
# is deliberately never logged because it may contain financial details.
class PlaidError < StandardError
  CODE_PATTERN = /\A[A-Z][A-Z0-9_]{0,63}\z/
  FALLBACK_MESSAGE = "Plaid could not complete the request."

  attr_reader :code, :retryable

  def initialize(code:, message:, retryable: false)
    @code = code
    @retryable = retryable
    super(message)
  end

  def self.from_api(error)
    body = JSON.parse(error.response_body.to_s)
    return new(code: "PLAID_ERROR", message: FALLBACK_MESSAGE) unless body.is_a?(Hash)

    raw_code = body["error_code"].to_s
    code = raw_code.match?(CODE_PATTERN) ? raw_code : "PLAID_ERROR"
    display_message = body["display_message"]
    display_message = if display_message.is_a?(String)
      display_message.strip.first(250).presence
    end
    new(
      code:,
      message: display_message || FALLBACK_MESSAGE,
      retryable: body["error_type"] == "API_ERROR" || code.start_with?("INTERNAL_SERVER")
    )
  rescue JSON::ParserError
    new(code: "PLAID_ERROR", message: FALLBACK_MESSAGE)
  end
end
