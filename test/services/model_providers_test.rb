require "test_helper"

class ModelProvidersTest < ActiveSupport::TestCase
  Setting = Data.define(:provider_type, :base_url, :model_identifier, :api_key, :timeout_seconds)

  test "Ollama adapter reads native chat content" do
    setting = Setting.new(provider_type: "ollama", base_url: "http://127.0.0.1:11434", model_identifier: "local", api_key: nil, timeout_seconds: 5)
    adapter = ModelProviders::Ollama.new(setting)

    adapter.define_singleton_method(:post) { |*| { "message" => { "content" => "Local answer" } } }
    assert_equal "Local answer", adapter.chat(messages: [])
  end

  test "OpenAI-compatible adapter reads choices content" do
    setting = Setting.new(provider_type: "openai_compatible", base_url: "http://127.0.0.1:8080", model_identifier: "local", api_key: "key", timeout_seconds: 5)
    adapter = ModelProviders::OpenAICompatible.new(setting)

    adapter.define_singleton_method(:post) { |*| { "choices" => [ { "message" => { "content" => "Compatible answer" } } ] } }
    assert_equal "Compatible answer", adapter.chat(messages: [])
  end

  test "factory selects both supported adapters and rejects unknown providers" do
    ollama = Setting.new(provider_type: "ollama", base_url: "http://127.0.0.1:11434", model_identifier: "local", api_key: nil, timeout_seconds: 5)
    compatible = Setting.new(provider_type: "openai_compatible", base_url: "https://models.example.com", model_identifier: "remote", api_key: nil, timeout_seconds: 5)
    unknown = Setting.new(provider_type: "unknown", base_url: "https://models.example.com", model_identifier: "remote", api_key: nil, timeout_seconds: 5)

    assert_instance_of ModelProviders::Ollama, ModelProviders.for(ollama)
    assert_instance_of ModelProviders::OpenAICompatible, ModelProviders.for(compatible)
    assert_raises(ArgumentError) { ModelProviders.for(unknown) }
  end

  test "connection test returns safe success and failure shapes" do
    setting = Setting.new(provider_type: "ollama", base_url: "http://127.0.0.1:11434", model_identifier: "local", api_key: nil, timeout_seconds: 5)
    adapter = ModelProviders::Ollama.new(setting)
    adapter.define_singleton_method(:chat) { |messages:| messages && "connected" }
    assert_equal({ ok: true, message: "Connected to local." }, adapter.test_connection)

    adapter.define_singleton_method(:chat) { |messages:| raise ModelProviders::Error, "Safe failure" }
    assert_equal({ ok: false, message: "Safe failure" }, adapter.test_connection)
  end
end
