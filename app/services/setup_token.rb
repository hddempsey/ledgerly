require "digest"
require "securerandom"

class SetupToken
  # Tests use a different file so they cannot consume a developer's real token.
  FILENAMES = { true => "first_run_setup_token.test", false => "first_run_setup_token" }.freeze
  PATH = Rails.root.join("storage", FILENAMES.fetch(Rails.env.test?))

  def self.generate!
    token = SecureRandom.urlsafe_base64(32)
    File.write(PATH, token, mode: "w", perm: 0o600)
    File.chmod(0o600, PATH)
    token
  end

  def self.valid?(candidate)
    expected = ENV["FIRST_RUN_SETUP_TOKEN"].presence || File.read(PATH).strip.presence
    return false if expected.blank? || candidate.blank?

    ActiveSupport::SecurityUtils.secure_compare(Digest::SHA256.hexdigest(candidate), Digest::SHA256.hexdigest(expected))
  rescue Errno::ENOENT
    false
  end

  def self.consume!
    File.delete(PATH) if PATH.exist?
  end
end
