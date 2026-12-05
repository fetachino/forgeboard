# Encrypts GitHub OAuth tokens and per-repository webhook secrets at rest.
#
# Provide explicit keys in production. When they are absent, keys are derived
# deterministically from SECRET_KEY_BASE, which keeps local development and
# tests working without extra configuration.
generator = Rails.application.key_generator

Rails.application.config.active_record.encryption.primary_key =
  ENV["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"].presence ||
  generator.generate_key("forgeboard/active-record-encryption/primary", 32)

Rails.application.config.active_record.encryption.deterministic_key =
  ENV["ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY"].presence ||
  generator.generate_key("forgeboard/active-record-encryption/deterministic", 32)

Rails.application.config.active_record.encryption.key_derivation_salt =
  ENV["ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT"].presence ||
  generator.generate_key("forgeboard/active-record-encryption/salt", 32)
