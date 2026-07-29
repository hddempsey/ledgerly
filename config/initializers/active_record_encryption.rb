credentials = Rails.application.credentials

Rails.application.config.active_record.encryption.primary_key =
  ENV["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"].presence || credentials.dig(:active_record_encryption, :primary_key)
Rails.application.config.active_record.encryption.deterministic_key =
  ENV["ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY"].presence || credentials.dig(:active_record_encryption, :deterministic_key)
Rails.application.config.active_record.encryption.key_derivation_salt =
  ENV["ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT"].presence || credentials.dig(:active_record_encryption, :key_derivation_salt)

if Rails.env.test?
  Rails.application.config.active_record.encryption.primary_key ||= "test-primary-key-that-is-at-least-32-bytes"
  Rails.application.config.active_record.encryption.deterministic_key ||= "test-deterministic-key-at-least-32-bytes"
  Rails.application.config.active_record.encryption.key_derivation_salt ||= "test-key-derivation-salt"
end
