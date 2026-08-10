require "ipaddr"
require "openssl"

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
    HOSTNAME_PATTERN = ModelSetting::HOSTNAME_PATTERN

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
      uri = secure_uri(path)
      request = Net::HTTP::Post.new(uri)
      request["Content-Type"] = "application/json"
      request["Authorization"] = "Bearer #{@setting.api_key}" if @setting.api_key.present?
      request.body = JSON.generate(payload)
      deadline = monotonic_time + @setting.timeout_seconds

      # Passing nil as the proxy address prevents Net::HTTP from honoring
      # HTTP_PROXY. Otherwise even a loopback URL could send its API key and
      # approved financial payload through an environment-controlled proxy.
      http = Net::HTTP.new(uri.host, uri.port, nil)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = @setting.timeout_seconds
      http.read_timeout = @setting.timeout_seconds
      if http.use_ssl?
        # Make the transport guarantee explicit instead of depending on library
        # defaults that could change during a Ruby upgrade.
        http.verify_mode = OpenSSL::SSL::VERIFY_PEER
        http.min_version = OpenSSL::SSL::TLS1_2_VERSION
      end
      response_body = nil
      http.start do |connection|
        connection.request(request) do |response|
          raise Error, "Model server returned HTTP #{response.code}." unless response.is_a?(Net::HTTPSuccess)

          response_body = read_bounded_body(response, deadline:)
        end
      end

      JSON.parse(response_body)
    rescue JSON::ParserError
      raise Error, "Model server returned invalid JSON."
    rescue OpenSSL::SSL::SSLError
      raise Error, "Could not establish a verified TLS connection to the model server."
    rescue SocketError, SystemCallError, Timeout::Error, Net::OpenTimeout, Net::ReadTimeout
      raise Error, "Could not reach the model server."
    end

    def secure_uri(path)
      base = URI.parse(@setting.base_url)
      unless base.is_a?(URI::HTTP) && valid_host?(base.hostname) && base.port.between?(1, 65_535) &&
          base.userinfo.blank? && base.query.blank? && base.fragment.blank? && base.path.in?([ "", "/" ])
        raise Error, "Model server URL is invalid."
      end
      if base.scheme == "http" && !loopback_host?(base.hostname)
        raise Error, "Remote model servers must use HTTPS."
      end
      base + path
    rescue URI::InvalidURIError
      raise Error, "Model server URL is invalid."
    end

    def read_bounded_body(response, deadline:)
      body = +""
      response.read_body do |chunk|
        raise Error, "Model request exceeded its total timeout." if monotonic_time > deadline

        body << chunk
        raise Error, "Model response exceeded 1 MB." if body.bytesize > MAX_RESPONSE_BYTES
      end
      body
    end

    def monotonic_time
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def loopback_host?(host)
      host == "localhost" || IPAddr.new(host).loopback?
    rescue IPAddr::InvalidAddressError
      false
    end


    def valid_host?(host)
      return false if host.blank?

      IPAddr.new(host)
      true
    rescue IPAddr::InvalidAddressError
      host.to_s.match?(HOSTNAME_PATTERN)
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
