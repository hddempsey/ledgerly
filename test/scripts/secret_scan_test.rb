require "test_helper"
require_relative "../../script/secret_scan"
require "stringio"

class SecretScanTest < ActiveSupport::TestCase
  test "GitHub combines the strict repository scan with actionable TruffleHog results" do
    workflow = File.read(Rails.root.join(".github/workflows/ci.yml"))

    assert_includes workflow, "run: bin/secret-scan"
    assert_includes workflow, 'extra_args: "--exclude-detectors=uri"'
  end

  test "detects credentialed URLs except the exact reserved security fixture" do
    scanner = LedgerlySecretScanner.new
    credentialed_url = [ "https://owner", "real-password@finance.example" ].join(":")

    finding = scanner.findings_in(credentialed_url, source: "config.txt").sole
    assert_equal "URL credentials", finding.kind
    assert_empty scanner.findings_in("https://user:password@models.example.com", source: "security_test.rb")
  end

  test "detects high-confidence secrets without returning their values" do
    secret = "sk-#{"a" * 24}"
    finding = LedgerlySecretScanner.new.findings_in(secret, source: "example.txt").sole

    assert_equal "OpenAI API key", finding.kind
    assert_equal "example.txt", finding.source
    assert_not_includes finding.inspect, secret
  end

  test "allows clearly synthetic fixture values" do
    assignment = "OPENAI_API_KEY=synthetic-#{"a" * 24}"

    assert_empty LedgerlySecretScanner.new.findings_in(assignment, source: "fixture.txt")
  end

  test "does not allow a safe marker hidden inside an otherwise secret-looking value" do
    disguised_secret = "sk-#{"a" * 10}canary#{"b" * 10}"

    assert_equal 1, LedgerlySecretScanner.new.findings_in(disguised_secret, source: "leak.txt").size
  end

  test "generic environment credentials cannot hide behind ambiguous placeholder words" do
    assignment = [ "DATABASE_PASSWORD", "=", "changeme-production-2026" ].join

    finding = LedgerlySecretScanner.new.findings_in(assignment, source: "leak.env").sole
    assert_equal "credential assignment", finding.kind
  end

  test "the working tree and repository history contain no detected secrets" do
    assert_empty LedgerlySecretScanner.new.scan
  end

  test "reporting redacts findings and returns a failing status" do
    secret = "sk-#{"b" * 24}"
    finding = LedgerlySecretScanner.new.findings_in(secret, source: "sample.txt").sole
    scanner = Struct.new(:scan).new([ finding ])
    output = StringIO.new
    error = StringIO.new

    assert_equal 1, LedgerlySecretScanner.run(scanner:, out: output, error:)
    assert_empty output.string
    assert_includes error.string, "sample.txt:1: OpenAI API key"
    assert_not_includes error.string, secret
  end

  test "reporting returns success when no findings exist" do
    scanner = Struct.new(:scan).new([])
    output = StringIO.new

    assert_equal 0, LedgerlySecretScanner.run(scanner:, out: output, error: StringIO.new)
    assert_equal "Secret scan passed.\n", output.string
  end
end
