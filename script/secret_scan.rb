# frozen_string_literal: true

require "open3"

# LedgerlySecretScanner is a dependency-free local guard for high-confidence
# credential formats. GitHub Actions also runs TruffleHog over the full history;
# this smaller scanner keeps the same basic protection available through bin/ci.
class LedgerlySecretScanner
  Finding = Data.define(:source, :line_number, :kind)

  DETECTORS = {
    "private key" => /-----BEGIN [A-Z ]*PRIVATE KEY-----/,
    "OpenAI API key" => /\bsk-(?:proj-)?[A-Za-z0-9_-]{20,}\b/,
    "GitHub token" => /\bgh[opusr]_[A-Za-z0-9]{20,}\b/,
    "AWS access key" => /\b(?:AKIA|ASIA)[A-Z0-9]{16}\b/,
    "Slack token" => /\bxox[baprs]-[A-Za-z0-9-]{10,}\b/,
    "URL credentials" => %r{\b[a-z][a-z0-9+.-]*://[^\s/@:]+:[^\s/@]+@(?:\[[0-9a-f:]+\]|[a-z0-9.-]+)(?::\d{1,5})?}i,
    "credential assignment" => /\b[A-Z][A-Z0-9_]*(?:PASSWORD|API_KEY|SECRET|TOKEN|PRIVATE_KEY|CLIENT_ID)\s*[:=]\s*["']?[^\s"'#]{8,}/
  }.freeze
  SAFE_EXACT_MATCHES = %w[https://user:password@models.example.com].freeze
  SAFE_PREFIXES = %w[synthetic example placeholder your generate-with-bin-setup].freeze
  TOKEN_PREFIX = /\A(?:sk-(?:proj-)?|gh[opusr]_|xox[baprs]-)/i
  SKIPPED_PATH_PREFIXES = %w[coverage/ log/ public/assets/ storage/ tmp/ vendor/].freeze

  def initialize(root: File.expand_path("..", __dir__))
    @root = root
  end

  def self.run(scanner: new, out: $stdout, error: $stderr)
    findings = scanner.scan
    if findings.empty?
      out.puts "Secret scan passed."
      0
    else
      error.puts "Potential secrets found; values are redacted:"
      findings.each { |finding| error.puts "#{finding.source}:#{finding.line_number}: #{finding.kind}" }
      1
    end
  end

  def scan
    (scan_working_tree + scan_history).uniq
  end

  def findings_in(text, source:)
    text.each_line.with_index(1).filter_map do |line, line_number|
      kind, match = DETECTORS.lazy.filter_map do |candidate_kind, detector|
        candidate_match = detector.match(line)
        [ candidate_kind, candidate_match ] if candidate_match
      end.first
      next unless match
      next if safe_fixture_value?(match[0])

      Finding.new(source:, line_number:, kind:)
    end
  end

  private

  attr_reader :root

  def scan_working_tree
    output, status = Open3.capture2(
      "git", "ls-files", "--cached", "--others", "--exclude-standard", "-z",
      chdir: root
    )
    raise "Could not list repository files for secret scanning." unless status.success?

    output.split("\0").filter_map do |path|
      next if skipped_path?(path)

      contents = File.binread(File.join(root, path)).force_encoding(Encoding::UTF_8)
      next unless contents.valid_encoding?

      findings_in(contents, source: path)
    rescue Errno::ENOENT
      # A file can disappear between git's snapshot and the read. The next run
      # will use the new working-tree state, so there is nothing useful to scan.
      nil
    end.flatten
  end

  def safe_fixture_value?(matched_text)
    return true if SAFE_EXACT_MATCHES.include?(matched_text)

    candidate = matched_text.split(/[:=]/, 2).last
    candidate = candidate.delete_prefix('"').delete_prefix("'").sub(TOKEN_PREFIX, "")
    SAFE_PREFIXES.any? do |prefix|
      candidate.match?(/\A#{Regexp.escape(prefix)}(?:[-_]|\z)/i)
    end
  end

  def scan_history
    findings = []
    input, output, wait_thread = Open3.popen2(
      "git", "log", "--all", "-p", "--no-ext-diff", "--no-textconv",
      "--format=commit %H", chdir: root
    )
    input.close

    current_commit = "unknown"
    current_path = "unknown"
    output.each_line.with_index(1) do |line, line_number|
      current_commit = line.delete_prefix("commit ").strip if line.start_with?("commit ")
      current_path = line.split(" b/", 2).last.strip if line.start_with?("diff --git ")
      next if skipped_path?(current_path)

      findings.concat(findings_in(line, source: "history:#{current_commit}:#{current_path}").map do |finding|
        finding.with(line_number:)
      end)
    end
    raise "Could not read repository history for secret scanning." unless wait_thread.value.success?

    findings
  ensure
    input&.close unless input&.closed?
    output&.close unless output&.closed?
  end

  def skipped_path?(path)
    SKIPPED_PATH_PREFIXES.any? { |prefix| path.start_with?(prefix) }
  end
end

if $PROGRAM_NAME == __FILE__
  exit LedgerlySecretScanner.run
end
