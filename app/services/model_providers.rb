module ModelProviders
  def self.for(setting)
    case setting.provider_type
    when "ollama" then Ollama.new(setting)
    when "openai_compatible" then OpenAICompatible.new(setting)
    else raise ArgumentError, "Unsupported model provider"
    end
  end

  class Error < StandardError; end

  # Shared HTTP behavior keeps provider adapters small and gives both the same
  # timeout, JSON parsing, error handling, and response-size safety.
  class Base
    MAX_RESPONSE_BYTES = 1.megabyte

    def initialize(setting)
      @setting = setting
    end

    def test_connection
      chat(messages: [ { role: "user", content: "Reply with the single word: connected" } ])
      { ok: true, message: "Connected to #{@setting.model_identifier}." }
    rescue Error => error
      { ok: false, message: error.message }
    end

    private

    def post(path, payload)
      base = URI.parse(@setting.base_url)
      uri = base + path
      request = Net::HTTP::Post.new(uri)
      request["Content-Type"] = "application/json"
      request["Authorization"] = "Bearer #{@setting.api_key}" if @setting.api_key.present?
      request.body = JSON.generate(payload)

      response = Net::HTTP.start(
        uri.host,
        uri.port,
        use_ssl: uri.scheme == "https",
        open_timeout: @setting.timeout_seconds,
        read_timeout: @setting.timeout_seconds
      ) { |http| http.request(request) }
      raise Error, "Model server returned HTTP #{response.code}." unless response.is_a?(Net::HTTPSuccess)
      raise Error, "Model response exceeded 1 MB." if response.body.bytesize > MAX_RESPONSE_BYTES

      JSON.parse(response.body)
    rescue JSON::ParserError
      raise Error, "Model server returned invalid JSON."
    rescue SocketError, SystemCallError, Timeout::Error, Net::OpenTimeout, Net::ReadTimeout => error
      raise Error, "Could not reach model server: #{error.message}"
    end
  end

  class Ollama < Base
    def chat(messages:)
      body = post("/api/chat", model: @setting.model_identifier, messages:, stream: false, tools: [])
      body.dig("message", "content").presence || raise(Error, "Ollama response did not include content.")
    end
  end

  class OpenAICompatible < Base
    def chat(messages:)
      body = post("/v1/chat/completions", model: @setting.model_identifier, messages:)
      body.dig("choices", 0, "message", "content").presence || raise(Error, "Compatible server response did not include content.")
    end
  end
end
