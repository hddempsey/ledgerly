require "test_helper"
require "openssl"

class ModelProvidersHttpTest < ActiveSupport::TestCase
  Setting = Data.define(:provider_type, :base_url, :model_identifier, :api_key, :timeout_seconds)

  class FakeHttp
    attr_accessor :use_ssl, :open_timeout, :read_timeout, :verify_mode, :min_version
    attr_reader :request_value

    def start
      yield self
    end

    def use_ssl?
      !!use_ssl
    end

    def request(request)
      @request_value = request
      response = Net::HTTPOK.new("1.1", "200", "OK")
      body = JSON.generate(choices: [ { message: { content: "Secure answer" } } ])
      response.define_singleton_method(:read_body) { |&block| block.call(body) }
      yield response if block_given?
      response
    end
  end

  class StreamingHttp < FakeHttp
    attr_reader :chunks_read

    def initialize(chunks)
      @chunks = chunks
      @chunks_read = 0
    end

    def request(request)
      @request_value = request
      raise "A streaming response block is required" unless block_given?

      chunks = @chunks
      counter = self
      response = Net::HTTPOK.new("1.1", "200", "OK")
      response.define_singleton_method(:read_body) do |&block|
        chunks.each do |chunk|
          counter.increment_chunks_read
          block.call(chunk)
        end
      end
      yield response
      response
    end

    def increment_chunks_read
      @chunks_read += 1
    end
  end

  test "uses verified TLS 1.2 or newer for a remote HTTPS provider" do
    fake_http = FakeHttp.new
    adapter = adapter_for(base_url: "https://models.example.com", api_key: "synthetic-key")

    with_http(fake_http) do
      assert_equal "Secure answer", adapter.chat(messages: [ { role: "user", content: "hello" } ])
    end

    assert fake_http.use_ssl
    assert_equal OpenSSL::SSL::VERIFY_PEER, fake_http.verify_mode
    assert_equal OpenSSL::SSL::TLS1_2_VERSION, fake_http.min_version
    assert_equal 7, fake_http.open_timeout
    assert_equal 7, fake_http.read_timeout
    assert_equal "Bearer synthetic-key", fake_http.request_value["Authorization"]
  end

  test "bypasses environment proxies even for loopback HTTP" do
    fake_http = FakeHttp.new
    adapter = adapter_for(base_url: "http://127.0.0.1:8080", api_key: "synthetic-key")

    with_http(fake_http) do |new_calls|
      adapter.chat(messages: [])

      assert_equal [ "127.0.0.1", 8080, nil ], new_calls.sole.first
    end
  end

  test "refuses a non-loopback plain HTTP provider before connecting" do
    adapter = adapter_for(base_url: "http://models.example.com")

    error = assert_raises(ModelProviders::Error) { adapter.chat(messages: []) }

    assert_equal "Remote model servers must use HTTPS.", error.message
  end

  test "rejects an invalid provider URL safely" do
    adapter = adapter_for(base_url: "http://[invalid")

    assert_equal "Model server URL is invalid.", assert_raises(ModelProviders::Error) { adapter.chat(messages: []) }.message
  end

  test "transport validation rejects unsafe URLs even if model validation was bypassed" do
    [
      "ftp://models.example.com",
      "https://user:password@models.example.com",
      "https://models.example.com?token=value",
      "https://models.example.com#fragment",
      "https://models.example.com/unexpected/path",
      "https://bad_host.example",
      "https://models.example.com:99999",
      "https://"
    ].each do |base_url|
      error = assert_raises(ModelProviders::Error) do
        adapter_for(base_url:).chat(messages: [])
      end

      assert_equal "Model server URL is invalid.", error.message
    end
  end

  test "omits authorization when no API key is configured" do
    stub_request(:post, "http://127.0.0.1:8080/v1/chat/completions")
      .to_return(status: 200, body: JSON.generate(choices: [ { message: { content: "Local answer" } } ]))

    assert_equal "Local answer", adapter_for.chat(messages: [])
    assert_requested(:post, "http://127.0.0.1:8080/v1/chat/completions") do |request|
      request.headers["Authorization"].nil?
    end
  end

  test "returns bounded safe errors for HTTP JSON size and timeout failures" do
    adapter = adapter_for

    stub_request(:post, %r{/v1/chat/completions}).to_return(status: 500, body: "synthetic-secret-response")
    error = assert_raises(ModelProviders::Error) { adapter.chat(messages: []) }
    assert_equal "Model server returned HTTP 500.", error.message
    assert_not_includes error.message, "synthetic-secret-response"

    stub_request(:post, %r{/v1/chat/completions}).to_return(status: 200, body: "not-json")
    assert_equal "Model server returned invalid JSON.", assert_raises(ModelProviders::Error) { adapter.chat(messages: []) }.message

    stub_request(:post, %r{/v1/chat/completions}).to_return(status: 200, body: "x" * (1.megabyte + 1))
    assert_equal "Model response exceeded 1 MB.", assert_raises(ModelProviders::Error) { adapter.chat(messages: []) }.message

    stub_request(:post, %r{/v1/chat/completions}).to_timeout
    timeout_error = assert_raises(ModelProviders::Error) { adapter.chat(messages: []) }
    assert_equal "Could not reach the model server.", timeout_error.message
  end

  test "returns a safe error when verified TLS cannot be established" do
    stub_request(:post, "https://models.example.com/v1/chat/completions")
      .to_raise(OpenSSL::SSL::SSLError.new("synthetic-certificate-detail"))

    error = assert_raises(ModelProviders::Error) do
      adapter_for(base_url: "https://models.example.com").chat(messages: [])
    end

    assert_equal "Could not establish a verified TLS connection to the model server.", error.message
    assert_not_includes error.message, "synthetic-certificate-detail"
  end

  test "stops streaming a response immediately after the size limit" do
    fake_http = StreamingHttp.new([ "x" * 1.megabyte, "y", "unread-sensitive-tail" ])

    error = with_http(fake_http) do
      assert_raises(ModelProviders::Error) { adapter_for.chat(messages: []) }
    end

    assert_equal "Model response exceeded 1 MB.", error.message
    assert_equal 2, fake_http.chunks_read
  end

  test "stops a slow-drip response at a total wall-clock deadline" do
    fake_http = StreamingHttp.new([ "{", '"choices":[]}' ])
    adapter = adapter_for
    monotonic_times = [ 0.0, 1.0, 8.0 ]
    adapter.define_singleton_method(:monotonic_time) { monotonic_times.shift }

    error = with_http(fake_http) do
      assert_raises(ModelProviders::Error) { adapter.chat(messages: []) }
    end

    assert_equal "Model request exceeded its total timeout.", error.message
    assert_equal 2, fake_http.chunks_read
  end

  private

  def adapter_for(base_url: "http://127.0.0.1:8080", api_key: nil)
    setting = Setting.new(
      provider_type: "openai_compatible",
      base_url:,
      model_identifier: "local",
      api_key:,
      timeout_seconds: 7
    )
    ModelProviders::OpenAICompatible.new(setting)
  end

  def with_http(fake_http)
    original_new = Net::HTTP.method(:new)
    new_calls = []
    Net::HTTP.define_singleton_method(:new) do |*args, **kwargs|
      new_calls << [ args, kwargs ]
      fake_http
    end
    yield new_calls
  ensure
    Net::HTTP.define_singleton_method(:new, original_new)
  end
end
