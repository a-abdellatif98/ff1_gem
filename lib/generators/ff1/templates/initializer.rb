# frozen_string_literal: true

# FF1 Format Preserving Encryption Configuration
FF1::ActiveRecord.configure do |config|
  # Global encryption key - REQUIRED
  # Should be 16, 24, or 32 bytes for AES-128/192/256
  # Store securely using Rails credentials or environment variables
  # 
  # Example using Rails credentials:
  # config.global_key = Rails.application.credentials.ff1_encryption_key
  # 
  # Example using environment variable:
  # config.global_key = ENV['FF1_ENCRYPTION_KEY']&.b
  # 
  # For development/testing only (DO NOT use in production):
  config.global_key = SecureRandom.bytes(32) if Rails.env.development? || Rails.env.test?

  # Default encryption mode for all models
  # :reversible - FF1 encryption, can be decrypted with the key (default)
  # :one_way     - keyed one-way hash in the same format, cannot be decrypted
  config.default_mode = FF1::Modes::REVERSIBLE

  # Column names for soft delete functionality
  config.deleted_at_column = :deleted_at
  config.ff1_deleted_column = :ff1_deleted

  # Hide soft-deleted records from default queries (default: true)
  # Set to false to include soft-deleted records in queries by default
  config.hide_deleted_by_default = true
end

# Example model integration:
#
# class User < ApplicationRecord
#   include FF1::ActiveRecord
#   
#   # Encrypt email and phone with reversible encryption
#   ff1_encrypt :email, :phone, mode: :reversible
#   
#   # Store only a keyed one-way hash of the SSN
#   ff1_encrypt :ssn, mode: :one_way
# end
#
# Usage:
#   user = User.create(email: 'user@example.com', ssn: '123-45-6789')
#   puts user.email  # Automatically decrypted for reversible columns
#   puts user.ssn    # Shows "[ENCRYPTED]" for one-way columns
#   
#   # Soft delete
#   user.destroy     # Replaces encrypted columns with one-way hashes: pseudonymization, not erasure
#   
#   # Query scopes
#   User.ff1_active    # Non-deleted users
#   User.ff1_deleted   # Soft-deleted users
#   User.ff1_all       # All users (active + deleted)